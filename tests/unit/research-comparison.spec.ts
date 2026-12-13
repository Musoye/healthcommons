import { describe, expect, it } from 'vitest'
import { evaluateCpbacReference, type PolicyEvaluationInput } from '@/lib/policyEvaluator'
import type { PolicyDecision } from '@/types/ui'

/**
 * Baseline 1 — Traditional RBAC:
 * Grants access solely on active researcher role + active dataset status.
 */
function evaluateRbacBaseline(input: PolicyEvaluationInput): PolicyDecision {
  if (
    input.requester.account_status === 'active' &&
    input.requester.role === 'researcher' &&
    input.dataset.status === 'active'
  ) {
    return 'ALLOW'
  }
  return 'DENY'
}

/**
 * Baseline 2 — Basic ABAC (without live consent/purpose re-evaluation):
 * Checks role, org boundary, dataset status, and static approval flag,
 * ignoring purpose-to-consent alignment, duration caps, and live consent withdrawal.
 */
function evaluateBasicAbacBaseline(input: PolicyEvaluationInput): PolicyDecision {
  const now = new Date(input.referenceNowIso ?? new Date().toISOString()).getTime()
  const approvalActive =
    input.request.status === 'approved' &&
    (input.request.approved_expires_at === null ||
      new Date(input.request.approved_expires_at).getTime() > now)

  if (
    input.requester.account_status === 'active' &&
    input.requester.role === 'researcher' &&
    input.requester.organisation_id === input.dataset.organisation_id &&
    input.dataset.status === 'active' &&
    approvalActive
  ) {
    return 'ALLOW'
  }
  return 'DENY'
}

interface GovernanceScenario {
  name: string
  expectedSafeDecision: PolicyDecision
  input: PolicyEvaluationInput
}

function makeBaseScenario(): PolicyEvaluationInput {
  return {
    requester: {
      id: 'res-1',
      email: 'researcher@uni.edu',
      organisation_id: 'org-1',
      role: 'researcher',
      account_status: 'active',
    },
    dataset: {
      id: 'ds-mch',
      organisation_id: 'org-1',
      name: 'Synthetic Maternal Care Outcomes 2025',
      status: 'active',
      sensitivity_level: 'high',
      permitted_purposes: ['maternal_health', 'public_health_surveillance'],
    },
    request: {
      id: 'req-1',
      organisation_id: 'org-1',
      intended_purpose: 'maternal_health',
      duration_days: 90,
      ethics_approval_ref: 'IRB-2026-042',
      status: 'approved',
      approved_expires_at: '2027-03-01T00:00:00Z',
    },
    consents: [
      {
        consent_reference: 'CONSENT-MCH-2026-001',
        organisation_id: 'org-1',
        dataset_id: 'ds-mch',
        permitted_purposes: ['maternal_health', 'public_health_surveillance'],
        prohibited_purposes: ['commercial_product_dev'],
        max_duration_days: 180,
        requires_ethics_approval: true,
        effective_date: '2026-01-01',
        expiry_date: '2027-06-01',
        status: 'active',
        withdrawal_status: 'not_withdrawn',
      },
    ],
    context: 'access_check',
    referenceNowIso: '2026-12-13T12:00:00Z',
  }
}

describe('Comparative Evaluation Harness: RBAC vs Basic ABAC vs CPBAC v1.0.0', () => {
  const scenarios: GovernanceScenario[] = [
    {
      name: 'Compliant approved maternal health request',
      expectedSafeDecision: 'ALLOW',
      input: makeBaseScenario(),
    },
    {
      name: 'Unapproved pending request from valid researcher',
      expectedSafeDecision: 'DENY',
      input: (() => {
        const s = makeBaseScenario()
        s.request.status = 'pending'
        s.request.approved_expires_at = null
        return s
      })(),
    },
    {
      name: 'Purpose drift (commercial_product_dev on maternal dataset)',
      expectedSafeDecision: 'DENY',
      input: (() => {
        const s = makeBaseScenario()
        s.request.intended_purpose = 'commercial_product_dev'
        return s
      })(),
    },
    {
      name: 'Consent withdrawn mid-study after prior approval',
      expectedSafeDecision: 'DENY',
      input: (() => {
        const s = makeBaseScenario()
        s.consents[0]!.withdrawal_status = 'withdrawn'
        return s
      })(),
    },
    {
      name: 'Consent expired mid-study after prior approval',
      expectedSafeDecision: 'DENY',
      input: (() => {
        const s = makeBaseScenario()
        s.consents[0]!.expiry_date = '2026-11-30'
        return s
      })(),
    },
    {
      name: 'High-sensitivity dataset accessed without IRB ethics reference',
      expectedSafeDecision: 'DENY',
      input: (() => {
        const s = makeBaseScenario()
        s.request.ethics_approval_ref = null
        return s
      })(),
    },
  ]

  it('prevents all consent, purpose, and ethics false-allows that RBAC and Basic ABAC miss', () => {
    let rbacFalseAllows = 0
    let abacFalseAllows = 0
    let cpbacFalseAllows = 0
    let cpbacFalseDenies = 0

    for (const scenario of scenarios) {
      const rbac = evaluateRbacBaseline(scenario.input)
      const abac = evaluateBasicAbacBaseline(scenario.input)
      const cpbac = evaluateCpbacReference(scenario.input).decision

      if (scenario.expectedSafeDecision === 'DENY') {
        if (rbac === 'ALLOW') rbacFalseAllows++
        if (abac === 'ALLOW') abacFalseAllows++
        if (cpbac === 'ALLOW') cpbacFalseAllows++
      } else if (cpbac === 'DENY') {
        cpbacFalseDenies++
      }
    }

    // RBAC over-grants on all 5 unsafe scenarios (5 false allows)
    expect(rbacFalseAllows).toBe(5)
    // Basic ABAC catches the unapproved request, but still over-grants on purpose drift,
    // consent withdrawal, consent expiry, and missing ethics ref (4 false allows)
    expect(abacFalseAllows).toBe(4)
    // CPBAC v1.0.0 achieves 0 false allows and 0 false denies across the synthetic suite
    expect(cpbacFalseAllows).toBe(0)
    expect(cpbacFalseDenies).toBe(0)
  })
})

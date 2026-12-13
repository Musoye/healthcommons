import { describe, expect, it } from 'vitest'
import {
  CPBAC_POLICY_VERSION,
  evaluateCpbacReference,
  type PolicyEvaluationInput,
} from '@/lib/policyEvaluator'

function makeCompliantInput(
  overrides?: Partial<PolicyEvaluationInput>,
): PolicyEvaluationInput {
  return {
    requester: {
      id: 'user-res-1',
      email: 'researcher@university.edu',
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
    ...overrides,
  }
}

describe('CPBAC v1.0.0 Policy Engine Reference Rules (C1–C9)', () => {
  it('returns ALLOW with all 9 conditions passed for a fully compliant approved access_check', () => {
    const result = evaluateCpbacReference(makeCompliantInput())
    expect(result.policy_version).toBe(CPBAC_POLICY_VERSION)
    expect(result.decision).toBe('ALLOW')
    expect(result.failed_conditions).toHaveLength(0)
    expect(result.passed_conditions).toHaveLength(9)
  })

  it('denies immediately when consent is withdrawn after approval (dynamic withdrawal demo)', () => {
    const base = makeCompliantInput()
    base.consents[0]!.withdrawal_status = 'withdrawn'

    const result = evaluateCpbacReference(base)
    expect(result.decision).toBe('DENY')
    expect(result.failed_conditions.map((c) => c.code)).toContain('C5_CONSENT_ACTIVE')
    expect(result.failed_conditions[0]?.detail).toContain('CONSENT-MCH-2026-001')
  })

  it('denies when intended purpose violates dataset and consent permitted purposes (C4 & C6)', () => {
    const base = makeCompliantInput({ context: 'approval_gate' })
    base.request.intended_purpose = 'commercial_product_dev'

    const result = evaluateCpbacReference(base)
    expect(result.decision).toBe('DENY')
    const failedCodes = result.failed_conditions.map((c) => c.code)
    expect(failedCodes).toContain('C4_PURPOSE_ALLOWED')
    expect(failedCodes).toContain('C6_CONSENT_PURPOSE')
  })

  it('denies when requested duration exceeds consent max_duration_days or expiry date (C7)', () => {
    const base = makeCompliantInput({ context: 'review_check' })
    base.request.duration_days = 240 // exceeds 180-day cap

    const result = evaluateCpbacReference(base)
    expect(result.decision).toBe('DENY')
    expect(result.failed_conditions.map((c) => c.code)).toEqual(['C7_DURATION_LIMIT'])
  })

  it('denies high/restricted sensitivity requests missing an ethics approval reference (C8)', () => {
    const base = makeCompliantInput({ context: 'approval_gate' })
    base.request.ethics_approval_ref = null

    const result = evaluateCpbacReference(base)
    expect(result.decision).toBe('DENY')
    expect(result.failed_conditions.map((c) => c.code)).toEqual(['C8_SENSITIVITY_GUARD'])
  })

  it('enforces C1 (role/account), C2 (org boundary), C3 (dataset status), and C9 (approval expiry)', () => {
    const badRoleAndOrg = makeCompliantInput()
    badRoleAndOrg.requester.account_status = 'suspended'
    badRoleAndOrg.dataset.organisation_id = 'org-other'
    badRoleAndOrg.dataset.status = 'suspended'
    badRoleAndOrg.request.approved_expires_at = '2026-12-01T00:00:00Z'

    const result = evaluateCpbacReference(badRoleAndOrg)
    expect(result.decision).toBe('DENY')
    const failedCodes = result.failed_conditions.map((c) => c.code)
    expect(failedCodes).toContain('C1_ROLE_ELIGIBLE')
    expect(failedCodes).toContain('C2_ORG_BOUNDARY')
    expect(failedCodes).toContain('C3_DATASET_ACTIVE')
    expect(failedCodes).toContain('C9_GOVERNANCE_APPROVAL')
  })

  it('does not require C9_GOVERNANCE_APPROVAL during pre_check / review_check contexts', () => {
    const pending = makeCompliantInput({ context: 'pre_check' })
    pending.request.status = 'pending'
    pending.request.approved_expires_at = null

    const result = evaluateCpbacReference(pending)
    expect(result.decision).toBe('ALLOW')
    expect(result.passed_conditions).toHaveLength(8)
    expect(result.passed_conditions.map((c) => c.code)).not.toContain('C9_GOVERNANCE_APPROVAL')
  })
})

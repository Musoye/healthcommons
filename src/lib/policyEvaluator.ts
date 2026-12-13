import type {
  AccessRequestRow,
  ConsentRecordRow,
  DatasetRow,
  ProfileRow,
} from '@/types/database'
import type {
  PolicyConditionResult,
  PolicyEvaluationContext,
  PolicyEvaluationResult,
} from '@/types/policy'

export const CPBAC_POLICY_VERSION = 'cpbac-v1.0.0'

export interface PolicyEvaluationInput {
  requester: Pick<ProfileRow, 'id' | 'email' | 'organisation_id' | 'role' | 'account_status'>
  dataset: Pick<
    DatasetRow,
    'id' | 'organisation_id' | 'name' | 'status' | 'sensitivity_level' | 'permitted_purposes'
  >
  request: Pick<
    AccessRequestRow,
    | 'id'
    | 'organisation_id'
    | 'intended_purpose'
    | 'duration_days'
    | 'ethics_approval_ref'
    | 'status'
    | 'approved_expires_at'
  >
  consents: Array<
    Pick<
      ConsentRecordRow,
      | 'consent_reference'
      | 'organisation_id'
      | 'dataset_id'
      | 'permitted_purposes'
      | 'prohibited_purposes'
      | 'max_duration_days'
      | 'requires_ethics_approval'
      | 'effective_date'
      | 'expiry_date'
      | 'status'
      | 'withdrawal_status'
    >
  >
  context: PolicyEvaluationContext
  referenceNowIso?: string
}

function addDaysToIsoDate(isoDate: string, days: number): string {
  const [year, month, day] = isoDate.split('-').map(Number)
  const utc = new Date(Date.UTC(year!, month! - 1, day! + days))
  return utc.toISOString().slice(0, 10)
}

/**
 * Pure TypeScript reference implementation of `cpbac-v1.0.0` mirroring
 * `public.evaluate_access_policy` in `0007_policy_engine_rpc.sql`.
 *
 * SECURITY NOTE: Strictly for deterministic unit testing and offline research
 * benchmarking. Never use this client-side for authorization — PostgreSQL
 * `evaluate_access_policy` is the sole authoritative enforcement engine.
 */
export function evaluateCpbacReference(
  input: PolicyEvaluationInput,
): Omit<PolicyEvaluationResult, 'evaluation_id'> {
  const nowIso = input.referenceNowIso ?? new Date().toISOString()
  const todayIso = nowIso.slice(0, 10)
  const passed: PolicyConditionResult[] = []
  const failed: PolicyConditionResult[] = []

  // C1_ROLE_ELIGIBLE
  if (input.requester.account_status === 'active' && input.requester.role === 'researcher') {
    passed.push({
      code: 'C1_ROLE_ELIGIBLE',
      name: 'Requester Role & Account',
      detail: `Active researcher account verified (${input.requester.email}).`,
    })
  } else {
    failed.push({
      code: 'C1_ROLE_ELIGIBLE',
      name: 'Requester Role & Account',
      detail: 'Requester account is inactive or lacks an eligible researcher role.',
      severity: 'blocking',
    })
  }

  // C2_ORG_BOUNDARY
  if (
    input.requester.organisation_id === input.request.organisation_id &&
    input.dataset.organisation_id === input.request.organisation_id
  ) {
    passed.push({
      code: 'C2_ORG_BOUNDARY',
      name: 'Organisation Boundary',
      detail: 'Requester, access request, and dataset belong to the same organisation.',
    })
  } else {
    failed.push({
      code: 'C2_ORG_BOUNDARY',
      name: 'Organisation Boundary',
      detail: 'Request crosses an organisation boundary without a federation policy.',
      severity: 'blocking',
    })
  }

  // C3_DATASET_ACTIVE
  if (input.dataset.status === 'active') {
    passed.push({
      code: 'C3_DATASET_ACTIVE',
      name: 'Dataset Availability',
      detail: `Dataset "${input.dataset.name}" is active and open for governed access.`,
    })
  } else {
    failed.push({
      code: 'C3_DATASET_ACTIVE',
      name: 'Dataset Availability',
      detail: `Dataset "${input.dataset.name}" is currently "${input.dataset.status}" and unavailable for access.`,
      severity: 'blocking',
    })
  }

  // C4_PURPOSE_ALLOWED
  if (input.dataset.permitted_purposes.includes(input.request.intended_purpose)) {
    passed.push({
      code: 'C4_PURPOSE_ALLOWED',
      name: 'Dataset Purpose Alignment',
      detail: `Intended purpose "${input.request.intended_purpose}" is permitted by dataset "${input.dataset.name}".`,
    })
  } else {
    failed.push({
      code: 'C4_PURPOSE_ALLOWED',
      name: 'Dataset Purpose Alignment',
      detail: `Intended purpose "${input.request.intended_purpose}" is not permitted by dataset "${input.dataset.name}".`,
      severity: 'blocking',
    })
  }

  const datasetConsents = input.consents.filter(
    (c) =>
      c.dataset_id === input.dataset.id && c.organisation_id === input.dataset.organisation_id,
  )

  const activeConsents = datasetConsents.filter(
    (c) =>
      c.status === 'active' &&
      c.withdrawal_status === 'not_withdrawn' &&
      c.effective_date <= todayIso &&
      (c.expiry_date === null || c.expiry_date >= todayIso),
  )

  // C5_CONSENT_ACTIVE
  if (activeConsents.length > 0) {
    passed.push({
      code: 'C5_CONSENT_ACTIVE',
      name: 'Live Un-Withdrawn Consent',
      detail: `${activeConsents.length} active, un-withdrawn consent record(s) found for this dataset.`,
    })
  } else {
    const withdrawn = datasetConsents.find((c) => c.withdrawal_status !== 'not_withdrawn')
    const expired = datasetConsents.find(
      (c) => c.status === 'expired' || (c.expiry_date !== null && c.expiry_date < todayIso),
    )
    failed.push({
      code: 'C5_CONSENT_ACTIVE',
      name: 'Live Un-Withdrawn Consent',
      detail: withdrawn
        ? `No active consent available: consent record ${withdrawn.consent_reference} was withdrawn.`
        : expired
          ? `No active consent available: consent record ${expired.consent_reference} has expired.`
          : 'No active, un-withdrawn consent record exists for this dataset.',
      severity: 'blocking',
    })
  }

  // C6_CONSENT_PURPOSE
  const purposeConsents = activeConsents.filter(
    (c) =>
      c.permitted_purposes.includes(input.request.intended_purpose) &&
      !c.prohibited_purposes.includes(input.request.intended_purpose),
  )

  if (purposeConsents.length > 0) {
    passed.push({
      code: 'C6_CONSENT_PURPOSE',
      name: 'Consent Purpose Compatibility',
      detail: `${purposeConsents.length} active consent record(s) explicitly permit purpose "${input.request.intended_purpose}".`,
    })
  } else {
    const prohibited = activeConsents.find((c) =>
      c.prohibited_purposes.includes(input.request.intended_purpose),
    )
    failed.push({
      code: 'C6_CONSENT_PURPOSE',
      name: 'Consent Purpose Compatibility',
      detail: prohibited
        ? `Active consent ${prohibited.consent_reference} explicitly prohibits purpose "${input.request.intended_purpose}".`
        : `Active consent records do not permit intended purpose "${input.request.intended_purpose}".`,
      severity: 'blocking',
    })
  }

  // C7_DURATION_LIMIT
  const projectedEndIso = addDaysToIsoDate(todayIso, input.request.duration_days)
  const durationConsents = purposeConsents.filter(
    (c) =>
      (c.max_duration_days === null || input.request.duration_days <= c.max_duration_days) &&
      (c.expiry_date === null || projectedEndIso <= c.expiry_date),
  )

  if (durationConsents.length > 0) {
    passed.push({
      code: 'C7_DURATION_LIMIT',
      name: 'Consent Duration & Expiry',
      detail: `Requested duration (${input.request.duration_days} days) complies with matching consent duration and expiry limits.`,
    })
  } else {
    failed.push({
      code: 'C7_DURATION_LIMIT',
      name: 'Consent Duration & Expiry',
      detail: `Requested duration (${input.request.duration_days} days) exceeds applicable consent duration limit or consent expiry window.`,
      severity: 'blocking',
    })
  }

  // C8_SENSITIVITY_GUARD
  const anyConsentRequiresEthics = purposeConsents.some((c) => c.requires_ethics_approval)
  const requiresEthics =
    input.dataset.sensitivity_level === 'high' ||
    input.dataset.sensitivity_level === 'restricted' ||
    anyConsentRequiresEthics

  if (!requiresEthics) {
    passed.push({
      code: 'C8_SENSITIVITY_GUARD',
      name: 'Sensitivity & Ethics Safeguards',
      detail: `Dataset sensitivity (${input.dataset.sensitivity_level}) does not mandate an ethics approval reference.`,
    })
  } else if ((input.request.ethics_approval_ref ?? '').trim().length >= 3) {
    passed.push({
      code: 'C8_SENSITIVITY_GUARD',
      name: 'Sensitivity & Ethics Safeguards',
      detail: `Ethics approval reference "${input.request.ethics_approval_ref?.trim()}" supplied for ${input.dataset.sensitivity_level} sensitivity / ethics-gated consent.`,
    })
  } else {
    failed.push({
      code: 'C8_SENSITIVITY_GUARD',
      name: 'Sensitivity & Ethics Safeguards',
      detail: `Dataset sensitivity (${input.dataset.sensitivity_level}) or consent policy requires a valid ethics approval reference.`,
      severity: 'blocking',
    })
  }

  // C9_GOVERNANCE_APPROVAL (access_check only)
  if (input.context === 'access_check') {
    const isApproved = input.request.status === 'approved'
    const isWithinExpiry =
      input.request.approved_expires_at === null ||
      new Date(input.request.approved_expires_at).getTime() > new Date(nowIso).getTime()

    if (isApproved && isWithinExpiry) {
      passed.push({
        code: 'C9_GOVERNANCE_APPROVAL',
        name: 'Active Governance Approval',
        detail: 'Governance approval is currently active.',
      })
    } else {
      failed.push({
        code: 'C9_GOVERNANCE_APPROVAL',
        name: 'Active Governance Approval',
        detail:
          isApproved && !isWithinExpiry
            ? `Governance approval expired on ${input.request.approved_expires_at}.`
            : `Request does not hold an active governance approval (current status: "${input.request.status}").`,
        severity: 'blocking',
      })
    }
  }

  const decision = failed.length === 0 ? 'ALLOW' : 'DENY'
  const reason =
    decision === 'ALLOW'
      ? input.context === 'access_check'
        ? `Access allowed under ${CPBAC_POLICY_VERSION}: all ${passed.length} consent, purpose, sensitivity, and approval conditions passed.`
        : `Policy eligible under ${CPBAC_POLICY_VERSION}: all ${passed.length} pre-approval conditions passed.`
      : `Denied under ${CPBAC_POLICY_VERSION} (${failed.length} failed condition(s)): ${failed[0]?.detail ?? ''}`

  return {
    policy_version: CPBAC_POLICY_VERSION,
    context: input.context,
    decision,
    reason,
    passed_conditions: passed,
    failed_conditions: failed,
    evaluated_at: nowIso,
  }
}

import type { PolicyDecision } from './ui'

export type PolicyEvaluationContext =
  | 'pre_check'
  | 'review_check'
  | 'approval_gate'
  | 'access_check'

export type PolicyConditionCode =
  | 'C1_ROLE_ELIGIBLE'
  | 'C2_ORG_BOUNDARY'
  | 'C3_DATASET_ACTIVE'
  | 'C4_PURPOSE_ALLOWED'
  | 'C5_CONSENT_ACTIVE'
  | 'C6_CONSENT_PURPOSE'
  | 'C7_DURATION_LIMIT'
  | 'C8_SENSITIVITY_GUARD'
  | 'C9_GOVERNANCE_APPROVAL'

export interface PolicyConditionResult {
  code: PolicyConditionCode | string
  name: string
  detail: string
  severity?: 'blocking' | 'advisory'
}

export interface PolicyRuleSpec {
  code: PolicyConditionCode | string
  name: string
  contexts: PolicyEvaluationContext[]
}

export interface PolicyEvaluationResult {
  evaluation_id: string
  policy_version: string
  context: PolicyEvaluationContext
  decision: PolicyDecision
  reason: string
  passed_conditions: PolicyConditionResult[]
  failed_conditions: PolicyConditionResult[]
  evaluated_at: string
}

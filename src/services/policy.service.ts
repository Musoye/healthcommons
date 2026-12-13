import { requireSupabase } from '@/lib/supabase'
import type { PolicyEvaluationRow, PolicyVersionRow } from '@/types/database'
import type { PolicyEvaluationContext, PolicyEvaluationResult } from '@/types/policy'

export async function evaluateAccessPolicy(
  requestId: string,
  context: PolicyEvaluationContext = 'review_check',
): Promise<PolicyEvaluationResult> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('evaluate_access_policy', {
    p_request_id: requestId,
    p_context: context,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as PolicyEvaluationResult
}

export async function listPolicyVersions(): Promise<PolicyVersionRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('policy_versions')
    .select('*')
    .order('created_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as PolicyVersionRow[]
}

/**
 * Normalizes a persisted `policy_evaluations` row into the UI card shape.
 */
export function toPolicyEvaluationResult(row: PolicyEvaluationRow): PolicyEvaluationResult {
  return {
    evaluation_id: row.id,
    policy_version: row.policy_version,
    context: row.evaluation_context,
    decision: row.decision,
    reason: row.reason,
    passed_conditions: Array.isArray(row.passed_conditions) ? row.passed_conditions : [],
    failed_conditions: Array.isArray(row.failed_conditions) ? row.failed_conditions : [],
    evaluated_at: row.evaluated_at,
  }
}

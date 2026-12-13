import { requireSupabase } from '@/lib/supabase'
import type {
  AccessRequestRow,
  FinalizeAccessRequestResult,
  PolicyEvaluationRow,
  ReviewDecisionRow,
} from '@/types/database'

export type RecommendationType =
  | 'recommend_approve'
  | 'recommend_reject'
  | 'request_changes'

export type FinalDecisionAction = 'approved' | 'rejected' | 'revoked'

export async function startRequestReview(requestId: string): Promise<AccessRequestRow> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('start_request_review', {
    p_request_id: requestId,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as AccessRequestRow
}

export async function recordReviewRecommendation(params: {
  requestId: string
  decisionType: RecommendationType
  rationale: string
}): Promise<ReviewDecisionRow> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('record_review_recommendation', {
    p_request_id: params.requestId,
    p_decision_type: params.decisionType,
    p_rationale: params.rationale.trim(),
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as ReviewDecisionRow
}

export async function finalizeAccessRequest(params: {
  requestId: string
  action: FinalDecisionAction
  rationale: string
}): Promise<FinalizeAccessRequestResult> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('finalize_access_request', {
    p_request_id: params.requestId,
    p_action: params.action,
    p_rationale: params.rationale.trim(),
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as FinalizeAccessRequestResult
}

/**
 * Fetches recent policy evaluations for the organisation and indexes the latest
 * evaluation per request_id so Review Queue views avoid N+1 queries.
 */
export async function listLatestEvaluationsByRequest(): Promise<
  Map<string, PolicyEvaluationRow>
> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('policy_evaluations')
    .select('*')
    .order('evaluated_at', { ascending: false })
    .limit(500)

  if (error) {
    throw new Error(error.message)
  }

  const latestByRequest = new Map<string, PolicyEvaluationRow>()
  for (const row of (data ?? []) as PolicyEvaluationRow[]) {
    if (!latestByRequest.has(row.request_id)) {
      latestByRequest.set(row.request_id, row)
    }
  }
  return latestByRequest
}

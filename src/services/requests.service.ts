import { requireSupabase } from '@/lib/supabase'
import type {
  AccessRequestRow,
  PolicyEvaluationRow,
  ReviewDecisionRow,
} from '@/types/database'

export interface SubmitAccessRequestInput {
  datasetId: string
  projectTitle: string
  projectSummary: string
  intendedPurpose: string
  purposeJustification: string
  requestedDataScope: string
  durationDays: number
  ethicsApprovalRef?: string | null
}

export async function listAccessRequests(): Promise<AccessRequestRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('access_requests')
    .select('*')
    .order('created_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as AccessRequestRow[]
}

export async function getAccessRequestById(
  requestId: string,
): Promise<AccessRequestRow | null> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('access_requests')
    .select('*')
    .eq('id', requestId)
    .maybeSingle()

  if (error) {
    throw new Error(error.message)
  }

  return (data as AccessRequestRow | null) ?? null
}

export async function listRequestDecisions(
  requestId: string,
): Promise<ReviewDecisionRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('review_decisions')
    .select('*')
    .eq('request_id', requestId)
    .order('created_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as ReviewDecisionRow[]
}

export async function listRequestPolicyEvaluations(
  requestId: string,
): Promise<PolicyEvaluationRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('policy_evaluations')
    .select('*')
    .eq('request_id', requestId)
    .order('evaluated_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as PolicyEvaluationRow[]
}

export async function submitAccessRequest(
  input: SubmitAccessRequestInput,
): Promise<AccessRequestRow> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('submit_access_request', {
    p_dataset_id: input.datasetId,
    p_project_title: input.projectTitle.trim(),
    p_project_summary: input.projectSummary.trim(),
    p_intended_purpose: input.intendedPurpose,
    p_purpose_justification: input.purposeJustification.trim(),
    p_requested_data_scope: input.requestedDataScope.trim(),
    p_duration_days: input.durationDays,
    p_ethics_approval_ref: input.ethicsApprovalRef?.trim() || null,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as AccessRequestRow
}

export async function withdrawAccessRequest(
  requestId: string,
  reason?: string,
): Promise<AccessRequestRow> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('withdraw_access_request', {
    p_request_id: requestId,
    p_reason: reason?.trim() || null,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as AccessRequestRow
}

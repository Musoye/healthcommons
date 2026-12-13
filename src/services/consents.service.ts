import { requireSupabase } from '@/lib/supabase'
import type { ConsentRecordRow, DatasetConsentSummary } from '@/types/database'
import type { ConsentStatus, WithdrawalStatus } from '@/types/ui'

export interface ConsentUpsertInput {
  dataset_id: string
  consent_reference: string
  permitted_purposes: string[]
  prohibited_purposes: string[]
  restrictions_summary: string | null
  max_duration_days: number | null
  requires_ethics_approval: boolean
  effective_date: string
  expiry_date: string | null
  status: ConsentStatus
}

export async function listConsentRecords(): Promise<ConsentRecordRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('consent_records')
    .select('*')
    .order('updated_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as ConsentRecordRow[]
}

export async function listConsentsForDataset(datasetId: string): Promise<ConsentRecordRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('consent_records')
    .select('*')
    .eq('dataset_id', datasetId)
    .order('effective_date', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as ConsentRecordRow[]
}

export async function createConsentRecord(params: {
  organisationId: string
  actorId: string
  input: ConsentUpsertInput
}): Promise<ConsentRecordRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('consent_records')
    .insert({
      organisation_id: params.organisationId,
      dataset_id: params.input.dataset_id,
      consent_reference: params.input.consent_reference.trim(),
      permitted_purposes: params.input.permitted_purposes,
      prohibited_purposes: params.input.prohibited_purposes,
      restrictions_summary: params.input.restrictions_summary?.trim() || null,
      max_duration_days: params.input.max_duration_days,
      requires_ethics_approval: params.input.requires_ethics_approval,
      effective_date: params.input.effective_date,
      expiry_date: params.input.expiry_date || null,
      status: params.input.status,
      withdrawal_status: 'not_withdrawn',
      withdrawal_reason: null,
      created_by: params.actorId,
      updated_by: params.actorId,
    })
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as ConsentRecordRow
}

export async function updateConsentRecord(params: {
  consentId: string
  actorId: string
  input: ConsentUpsertInput
}): Promise<ConsentRecordRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('consent_records')
    .update({
      dataset_id: params.input.dataset_id,
      consent_reference: params.input.consent_reference.trim(),
      permitted_purposes: params.input.permitted_purposes,
      prohibited_purposes: params.input.prohibited_purposes,
      restrictions_summary: params.input.restrictions_summary?.trim() || null,
      max_duration_days: params.input.max_duration_days,
      requires_ethics_approval: params.input.requires_ethics_approval,
      effective_date: params.input.effective_date,
      expiry_date: params.input.expiry_date || null,
      status: params.input.status,
      updated_by: params.actorId,
    })
    .eq('id', params.consentId)
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as ConsentRecordRow
}

export async function recordConsentWithdrawal(params: {
  consentId: string
  actorId: string
  withdrawalStatus: Extract<WithdrawalStatus, 'withdrawn' | 'partially_withdrawn'>
  withdrawalReason: string
}): Promise<ConsentRecordRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('consent_records')
    .update({
      withdrawal_status: params.withdrawalStatus,
      withdrawal_reason: params.withdrawalReason.trim(),
      updated_by: params.actorId,
    })
    .eq('id', params.consentId)
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as ConsentRecordRow
}

export async function getDatasetConsentSummary(
  datasetId: string,
): Promise<DatasetConsentSummary> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('get_dataset_consent_summary', {
    p_dataset_id: datasetId,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as DatasetConsentSummary
}

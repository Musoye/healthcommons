import { requireSupabase } from '@/lib/supabase'
import type {
  DatasetRow,
  HealthDomainRow,
  ResearchPurposeRow,
} from '@/types/database'
import type { DatasetStatus, SensitivityLevel } from '@/types/ui'

export interface DatasetUpsertInput {
  health_domain_id: string
  name: string
  description: string
  sensitivity_level: SensitivityLevel
  data_owner: string
  permitted_purposes: string[]
  consent_requirements: string
  status: DatasetStatus
}

export async function listHealthDomains(): Promise<HealthDomainRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('health_domains')
    .select('*')
    .eq('is_active', true)
    .order('name', { ascending: true })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as HealthDomainRow[]
}

export async function createHealthDomain(params: {
  organisationId: string
  code: string
  name: string
  description?: string | null
}): Promise<HealthDomainRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('health_domains')
    .insert({
      organisation_id: params.organisationId,
      code: params.code.trim(),
      name: params.name.trim(),
      description: params.description?.trim() || null,
      is_active: true,
    })
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as HealthDomainRow
}

export async function listResearchPurposes(): Promise<ResearchPurposeRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('research_purposes')
    .select('*')
    .eq('is_active', true)
    .order('is_commercial', { ascending: true })
    .order('label', { ascending: true })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as ResearchPurposeRow[]
}

export async function listDatasets(): Promise<DatasetRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('datasets')
    .select('*')
    .order('updated_at', { ascending: false })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as DatasetRow[]
}

export async function getDatasetById(datasetId: string): Promise<DatasetRow | null> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('datasets')
    .select('*')
    .eq('id', datasetId)
    .maybeSingle()

  if (error) {
    throw new Error(error.message)
  }

  return (data as DatasetRow | null) ?? null
}

export async function createDataset(params: {
  organisationId: string
  actorId: string
  input: DatasetUpsertInput
}): Promise<DatasetRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('datasets')
    .insert({
      organisation_id: params.organisationId,
      health_domain_id: params.input.health_domain_id,
      name: params.input.name.trim(),
      description: params.input.description.trim(),
      sensitivity_level: params.input.sensitivity_level,
      data_owner: params.input.data_owner.trim(),
      permitted_purposes: params.input.permitted_purposes,
      consent_requirements: params.input.consent_requirements.trim(),
      status: params.input.status,
      created_by: params.actorId,
      updated_by: params.actorId,
    })
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as DatasetRow
}

export async function updateDataset(params: {
  datasetId: string
  actorId: string
  input: DatasetUpsertInput
}): Promise<DatasetRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('datasets')
    .update({
      health_domain_id: params.input.health_domain_id,
      name: params.input.name.trim(),
      description: params.input.description.trim(),
      sensitivity_level: params.input.sensitivity_level,
      data_owner: params.input.data_owner.trim(),
      permitted_purposes: params.input.permitted_purposes,
      consent_requirements: params.input.consent_requirements.trim(),
      status: params.input.status,
      updated_by: params.actorId,
    })
    .eq('id', params.datasetId)
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as DatasetRow
}

export async function updateDatasetStatus(params: {
  datasetId: string
  actorId: string
  status: DatasetStatus
}): Promise<DatasetRow> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('datasets')
    .update({
      status: params.status,
      updated_by: params.actorId,
    })
    .eq('id', params.datasetId)
    .select('*')
    .single()

  if (error) {
    throw new Error(error.message)
  }

  return data as DatasetRow
}

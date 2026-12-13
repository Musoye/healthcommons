import { requireSupabase } from '@/lib/supabase'
import type { AuditEntityType, AuditLogRow } from '@/types/database'

export interface AuditQueryParams {
  entityType?: AuditEntityType | ''
  actionExact?: string
  dateFrom?: string
  dateTo?: string
  page?: number
  pageSize?: number
}

export interface AuditPageResult {
  rows: AuditLogRow[]
  totalCount: number
}

export async function listAuditLogs(params: AuditQueryParams = {}): Promise<AuditPageResult> {
  const client = requireSupabase()
  const page = Math.max(1, params.page ?? 1)
  const pageSize = Math.min(100, Math.max(10, params.pageSize ?? 25))
  const from = (page - 1) * pageSize
  const to = from + pageSize - 1

  let query = client
    .from('audit_logs')
    .select('*', { count: 'exact' })
    .order('created_at', { ascending: false })
    .range(from, to)

  if (params.entityType) {
    query = query.eq('entity_type', params.entityType)
  }
  if (params.actionExact) {
    query = query.eq('action', params.actionExact)
  }
  if (params.dateFrom) {
    query = query.gte('created_at', `${params.dateFrom}T00:00:00.000Z`)
  }
  if (params.dateTo) {
    query = query.lte('created_at', `${params.dateTo}T23:59:59.999Z`)
  }

  const { data, error, count } = await query

  if (error) {
    throw new Error(error.message)
  }

  return {
    rows: (data ?? []) as AuditLogRow[],
    totalCount: count ?? (data?.length ?? 0),
  }
}

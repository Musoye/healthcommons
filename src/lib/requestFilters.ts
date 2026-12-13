import type { AccessRequestRow } from '@/types/database'
import type { RequestStatus } from '@/types/ui'

export interface AccessRequestFilterCriteria {
  search?: string
  status?: RequestStatus | ''
  datasetId?: string
  purposeCode?: string
}

export interface AccessRequestStats {
  total: number
  pending: number
  underReview: number
  approved: number
  rejected: number
  revokedOrExpired: number
  withdrawn: number
}

export function isRequestApprovalExpired(
  request: Pick<AccessRequestRow, 'status' | 'approved_expires_at'>,
  nowIso?: string,
): boolean {
  if (request.status !== 'approved' || !request.approved_expires_at) {
    return false
  }
  const now = nowIso ? new Date(nowIso).getTime() : Date.now()
  return new Date(request.approved_expires_at).getTime() <= now
}

export function getEffectiveRequestStatus(
  request: Pick<AccessRequestRow, 'status' | 'approved_expires_at'>,
  nowIso?: string,
): RequestStatus {
  if (isRequestApprovalExpired(request, nowIso)) {
    return 'expired'
  }
  return request.status
}

export function filterAccessRequests(
  requests: AccessRequestRow[],
  criteria: AccessRequestFilterCriteria,
  datasetNamesById?: Map<string, string>,
): AccessRequestRow[] {
  const query = (criteria.search ?? '').trim().toLowerCase()

  return requests.filter((req) => {
    const effectiveStatus = getEffectiveRequestStatus(req)

    if (criteria.status && effectiveStatus !== criteria.status) {
      return false
    }

    if (criteria.datasetId && req.dataset_id !== criteria.datasetId) {
      return false
    }

    if (criteria.purposeCode && req.intended_purpose !== criteria.purposeCode) {
      return false
    }

    if (query) {
      const datasetName = datasetNamesById?.get(req.dataset_id) ?? ''
      const haystack = [
        req.project_title,
        req.project_summary,
        req.intended_purpose,
        req.ethics_approval_ref ?? '',
        datasetName,
      ]
        .join(' ')
        .toLowerCase()
      if (!haystack.includes(query)) {
        return false
      }
    }

    return true
  })
}

export function computeRequestStats(
  requests: AccessRequestRow[],
  nowIso?: string,
): AccessRequestStats {
  const stats: AccessRequestStats = {
    total: requests.length,
    pending: 0,
    underReview: 0,
    approved: 0,
    rejected: 0,
    revokedOrExpired: 0,
    withdrawn: 0,
  }

  for (const req of requests) {
    const status = getEffectiveRequestStatus(req, nowIso)
    switch (status) {
      case 'pending':
        stats.pending++
        break
      case 'under_review':
        stats.underReview++
        break
      case 'approved':
        stats.approved++
        break
      case 'rejected':
        stats.rejected++
        break
      case 'revoked':
      case 'expired':
        stats.revokedOrExpired++
        break
      case 'withdrawn':
        stats.withdrawn++
        break
    }
  }

  return stats
}

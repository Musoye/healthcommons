import type { AuditEntityType, AuditLogRow } from '@/types/database'
import type { BadgeTone } from '@/types/ui'

export type AuditActionCategory =
  | ''
  | 'dataset'
  | 'consent'
  | 'request_review'
  | 'policy_access'
  | 'permission'

const ACTION_LABELS: Record<string, string> = {
  'dataset.created': 'Dataset Created',
  'dataset.updated': 'Dataset Updated',
  'dataset.status_changed': 'Dataset Status Changed',
  'consent.created': 'Consent Recorded',
  'consent.updated': 'Consent Updated',
  'consent.status_changed': 'Consent Status Changed',
  'consent.withdrawn': 'Consent Withdrawn',
  'request.submitted': 'Request Submitted',
  'request.under_review': 'Review Started',
  'request.withdrawn': 'Request Withdrawn',
  'request.approved': 'Request Approved',
  'request.rejected': 'Request Rejected',
  'request.revoked': 'Access Revoked',
  'review.recommended': 'Review Recommendation',
  'policy.evaluated': 'Policy Evaluated',
  'access.allowed': 'Access Allowed',
  'access.denied': 'Access Denied',
  'permission.role_changed': 'Role Changed',
  'permission.authority_changed': 'Approval Authority Changed',
}

const ACTION_TONES: Record<string, BadgeTone> = {
  'dataset.created': 'info',
  'dataset.updated': 'neutral',
  'dataset.status_changed': 'warning',
  'consent.created': 'info',
  'consent.updated': 'neutral',
  'consent.status_changed': 'warning',
  'consent.withdrawn': 'danger',
  'request.submitted': 'info',
  'request.under_review': 'info',
  'request.withdrawn': 'neutral',
  'request.approved': 'success',
  'request.rejected': 'danger',
  'request.revoked': 'danger',
  'review.recommended': 'info',
  'policy.evaluated': 'neutral',
  'access.allowed': 'success',
  'access.denied': 'danger',
  'permission.role_changed': 'warning',
  'permission.authority_changed': 'warning',
}

const ENTITY_LABELS: Record<AuditEntityType, string> = {
  dataset: 'Dataset',
  consent_record: 'Consent Record',
  access_request: 'Access Request',
  review_decision: 'Review Decision',
  policy_evaluation: 'Policy Evaluation',
  profile: 'User Profile',
}

export function formatAuditAction(action: string): string {
  return (
    ACTION_LABELS[action] ??
    action
      .replace(/[._]/g, ' ')
      .replace(/\b\w/g, (c) => c.toUpperCase())
  )
}

export function getAuditActionTone(action: string): BadgeTone {
  return ACTION_TONES[action] ?? 'neutral'
}

export function formatEntityType(entityType: AuditEntityType): string {
  return ENTITY_LABELS[entityType] ?? entityType
}

export function matchesActionCategory(action: string, category: AuditActionCategory): boolean {
  if (!category) return true
  switch (category) {
    case 'dataset':
      return action.startsWith('dataset.')
    case 'consent':
      return action.startsWith('consent.')
    case 'request_review':
      return action.startsWith('request.') || action.startsWith('review.')
    case 'policy_access':
      return action.startsWith('policy.') || action.startsWith('access.')
    case 'permission':
      return action.startsWith('permission.')
    default:
      return true
  }
}

export interface AuditClientFilterCriteria {
  search?: string
  category?: AuditActionCategory
}

export function filterAuditRowsClient(
  rows: AuditLogRow[],
  criteria: AuditClientFilterCriteria,
  actorNamesById?: Map<string, string>,
): AuditLogRow[] {
  const query = (criteria.search ?? '').trim().toLowerCase()

  return rows.filter((row) => {
    if (criteria.category && !matchesActionCategory(row.action, criteria.category)) {
      return false
    }

    if (query) {
      const actorName = row.actor_id ? (actorNamesById?.get(row.actor_id) ?? '') : 'system'
      const haystack = [
        row.action,
        formatAuditAction(row.action),
        row.summary,
        row.actor_role,
        actorName,
        row.entity_type,
        row.entity_id,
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

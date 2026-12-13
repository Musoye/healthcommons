import type { BadgeTone, UserRole } from '@/types/ui'

const ROLE_LABELS: Record<UserRole, string> = {
  org_admin: 'Organisation Admin',
  governance_reviewer: 'Governance Reviewer',
  researcher: 'Researcher',
}

const STATUS_LABELS: Record<string, string> = {
  // Requests
  pending: 'Pending',
  under_review: 'Under Review',
  approved: 'Approved',
  rejected: 'Rejected',
  revoked: 'Revoked',
  expired: 'Expired',
  withdrawn: 'Withdrawn',
  // Datasets & consents
  draft: 'Draft',
  active: 'Active',
  suspended: 'Suspended',
  archived: 'Archived',
  // Withdrawal states
  not_withdrawn: 'Not Withdrawn',
  partially_withdrawn: 'Partially Withdrawn',
  // Sensitivity
  low: 'Low Sensitivity',
  moderate: 'Moderate Sensitivity',
  high: 'High Sensitivity',
  restricted: 'Restricted',
  // Policy decisions
  ALLOW: 'Allow',
  DENY: 'Deny',
  // Recommendations
  recommend_approve: 'Recommend Approve',
  recommend_reject: 'Recommend Reject',
  request_changes: 'Request Changes',
}

const STATUS_TONES: Record<string, BadgeTone> = {
  // Positive / Active
  active: 'success',
  approved: 'success',
  ALLOW: 'success',
  not_withdrawn: 'success',
  recommend_approve: 'success',
  low: 'neutral',

  // In-progress / Informational
  pending: 'warning',
  under_review: 'info',
  moderate: 'info',
  draft: 'neutral',
  partially_withdrawn: 'warning',
  request_changes: 'warning',

  // High-caution / Denied / Terminated
  high: 'warning',
  restricted: 'danger',
  rejected: 'danger',
  revoked: 'danger',
  withdrawn: 'danger',
  DENY: 'danger',
  recommend_reject: 'danger',
  suspended: 'danger',

  // Inactive / Historical
  expired: 'neutral',
  archived: 'neutral',
}

export function formatRole(role: UserRole): string {
  return ROLE_LABELS[role] ?? role
}

export function formatStatusLabel(value: string): string {
  if (STATUS_LABELS[value]) {
    return STATUS_LABELS[value]
  }
  return value
    .replace(/_/g, ' ')
    .replace(/\b\w/g, (char) => char.toUpperCase())
}

export function getStatusTone(value: string): BadgeTone {
  return STATUS_TONES[value] ?? 'neutral'
}

export function formatDate(input: string | Date | null | undefined): string {
  if (!input) return '—'
  const date = typeof input === 'string' ? new Date(input) : input
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat('en-GB', {
    year: 'numeric',
    month: 'short',
    day: '2-digit',
  }).format(date)
}

export function formatDateTime(input: string | Date | null | undefined): string {
  if (!input) return '—'
  const date = typeof input === 'string' ? new Date(input) : input
  if (Number.isNaN(date.getTime())) return '—'
  return new Intl.DateTimeFormat('en-GB', {
    year: 'numeric',
    month: 'short',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).format(date)
}

export function formatDurationDays(days: number | null | undefined): string {
  if (days == null || days <= 0) return '—'
  if (days === 1) return '1 day'
  return `${days} days`
}

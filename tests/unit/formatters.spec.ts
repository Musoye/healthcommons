import { describe, expect, it } from 'vitest'
import {
  formatDate,
  formatDurationDays,
  formatRole,
  formatStatusLabel,
  getStatusTone,
} from '@/lib/formatters'

describe('formatters', () => {
  it('formats user roles into readable clinical governance labels', () => {
    expect(formatRole('org_admin')).toBe('Organisation Admin')
    expect(formatRole('governance_reviewer')).toBe('Governance Reviewer')
    expect(formatRole('researcher')).toBe('Researcher')
  })

  it('maps statuses and policy decisions to expected labels and semantic tones', () => {
    expect(formatStatusLabel('under_review')).toBe('Under Review')
    expect(formatStatusLabel('ALLOW')).toBe('Allow')
    expect(formatStatusLabel('DENY')).toBe('Deny')
    expect(formatStatusLabel('custom_state')).toBe('Custom State')

    expect(getStatusTone('approved')).toBe('success')
    expect(getStatusTone('ALLOW')).toBe('success')
    expect(getStatusTone('pending')).toBe('warning')
    expect(getStatusTone('DENY')).toBe('danger')
    expect(getStatusTone('withdrawn')).toBe('danger')
    expect(getStatusTone('expired')).toBe('neutral')
  })

  it('formats dates and duration safely for valid and empty inputs', () => {
    expect(formatDate(null)).toBe('—')
    expect(formatDate('not-a-date')).toBe('—')
    expect(formatDate('2026-12-13T00:00:00Z')).toContain('2026')

    expect(formatDurationDays(null)).toBe('—')
    expect(formatDurationDays(0)).toBe('—')
    expect(formatDurationDays(1)).toBe('1 day')
    expect(formatDurationDays(90)).toBe('90 days')
  })
})

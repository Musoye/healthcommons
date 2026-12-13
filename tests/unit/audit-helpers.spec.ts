import { describe, expect, it } from 'vitest'
import {
  filterAuditRowsClient,
  formatAuditAction,
  formatEntityType,
  getAuditActionTone,
  matchesActionCategory,
} from '@/lib/auditHelpers'
import type { AuditLogRow } from '@/types/database'

const sampleAuditRows: AuditLogRow[] = [
  {
    id: 'aud-1',
    organisation_id: 'org-1',
    actor_id: 'user-admin',
    actor_role: 'org_admin',
    action: 'consent.withdrawn',
    entity_type: 'consent_record',
    entity_id: 'cr-1',
    summary: 'Recorded withdrawn on consent CONSENT-MCH-2026-001: Community revoked consent.',
    details: { consent_reference: 'CONSENT-MCH-2026-001' },
    created_at: '2026-12-13T12:00:00Z',
  },
  {
    id: 'aud-2',
    organisation_id: 'org-1',
    actor_id: 'user-res',
    actor_role: 'researcher',
    action: 'access.denied',
    entity_type: 'policy_evaluation',
    entity_id: 'eval-1',
    summary: '[DENY] cpbac-v1.0.0 (access_check): No active consent available.',
    details: { decision: 'DENY', failed_codes: ['C5_CONSENT_ACTIVE'] },
    created_at: '2026-12-13T12:05:00Z',
  },
]

describe('auditHelpers', () => {
  it('formats audit actions, entity types, and semantic tones accurately', () => {
    expect(formatAuditAction('consent.withdrawn')).toBe('Consent Withdrawn')
    expect(formatAuditAction('access.allowed')).toBe('Access Allowed')
    expect(formatAuditAction('access.denied')).toBe('Access Denied')
    expect(getAuditActionTone('access.allowed')).toBe('success')
    expect(getAuditActionTone('access.denied')).toBe('danger')
    expect(getAuditActionTone('consent.withdrawn')).toBe('danger')
    expect(formatEntityType('policy_evaluation')).toBe('Policy Evaluation')
  })

  it('matches action categories and filters audit rows by category and search query', () => {
    expect(matchesActionCategory('consent.withdrawn', 'consent')).toBe(true)
    expect(matchesActionCategory('access.denied', 'policy_access')).toBe(true)
    expect(matchesActionCategory('request.approved', 'request_review')).toBe(true)
    expect(matchesActionCategory('dataset.created', 'consent')).toBe(false)

    const actorNames = new Map([
      ['user-admin', 'Dr. Grace Mensah'],
      ['user-res', 'Dr. Samuel Adeyemi'],
    ])

    expect(
      filterAuditRowsClient(sampleAuditRows, { category: 'policy_access' })[0]?.id,
    ).toBe('aud-2')
    expect(
      filterAuditRowsClient(sampleAuditRows, { search: 'grace mensah' }, actorNames)[0]?.id,
    ).toBe('aud-1')
    expect(
      filterAuditRowsClient(sampleAuditRows, { search: 'cpbac-v1.0.0' })[0]?.id,
    ).toBe('aud-2')
  })
})

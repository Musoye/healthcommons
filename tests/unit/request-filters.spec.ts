import { describe, expect, it } from 'vitest'
import {
  computeRequestStats,
  filterAccessRequests,
  getEffectiveRequestStatus,
  isRequestApprovalExpired,
} from '@/lib/requestFilters'
import type { AccessRequestRow } from '@/types/database'

const sampleRequests: AccessRequestRow[] = [
  {
    id: 'req-1',
    organisation_id: 'org-1',
    dataset_id: 'ds-1',
    requester_id: 'user-1',
    project_title: 'Maternal Clinic Follow-Up Study',
    project_summary: 'Evaluating antenatal visit completion rates across community clinics.',
    intended_purpose: 'maternal_health',
    purpose_justification: 'Required for maternal public-interest outcomes analysis.',
    requested_data_scope: 'Aggregate antenatal visit indicators.',
    duration_days: 90,
    ethics_approval_ref: 'IRB-2026-011',
    status: 'approved',
    decision_summary: 'Approved for 90 days.',
    decided_by: 'admin-1',
    decided_at: '2026-10-01T10:00:00Z',
    approved_expires_at: '2026-12-30T10:00:00Z',
    created_at: '2026-09-28T10:00:00Z',
    updated_at: '2026-10-01T10:00:00Z',
  },
  {
    id: 'req-2',
    organisation_id: 'org-1',
    dataset_id: 'ds-2',
    requester_id: 'user-1',
    project_title: 'Commercial Mental Health Model',
    project_summary: 'Training a proprietary commercial mental health screening app.',
    intended_purpose: 'commercial_product_dev',
    purpose_justification: 'Product research and commercial deployment.',
    requested_data_scope: 'Counselling utilisation aggregates.',
    duration_days: 180,
    ethics_approval_ref: null,
    status: 'rejected',
    decision_summary: 'Rejected: commercial purpose prohibited by dataset and consent.',
    decided_by: 'admin-1',
    decided_at: '2026-11-05T10:00:00Z',
    approved_expires_at: null,
    created_at: '2026-11-01T10:00:00Z',
    updated_at: '2026-11-05T10:00:00Z',
  },
  {
    id: 'req-3',
    organisation_id: 'org-1',
    dataset_id: 'ds-1',
    requester_id: 'user-1',
    project_title: 'Expired Postnatal Audit',
    project_summary: 'Short-term postnatal quality evaluation.',
    intended_purpose: 'service_quality_improvement',
    purpose_justification: 'Improving postnatal referral speed.',
    requested_data_scope: 'Postnatal follow-up counts.',
    duration_days: 30,
    ethics_approval_ref: 'IRB-2026-002',
    status: 'approved',
    decision_summary: 'Approved for 30 days.',
    decided_by: 'admin-1',
    decided_at: '2026-01-01T10:00:00Z',
    approved_expires_at: '2026-02-01T10:00:00Z',
    created_at: '2025-12-28T10:00:00Z',
    updated_at: '2026-01-01T10:00:00Z',
  },
]

describe('requestFilters', () => {
  it('detects expired approved requests accurately', () => {
    expect(isRequestApprovalExpired(sampleRequests[0]!, '2026-12-13T12:00:00Z')).toBe(false)
    expect(isRequestApprovalExpired(sampleRequests[2]!, '2026-12-13T12:00:00Z')).toBe(true)
    expect(getEffectiveRequestStatus(sampleRequests[2]!, '2026-12-13T12:00:00Z')).toBe('expired')
  })

  it('computes dashboard request statistics including expired approvals', () => {
    const stats = computeRequestStats(sampleRequests, '2026-12-13T12:00:00Z')
    expect(stats.total).toBe(3)
    expect(stats.approved).toBe(1)
    expect(stats.rejected).toBe(1)
    expect(stats.revokedOrExpired).toBe(1)
  })

  it('filters access requests by status, purpose, dataset, and search text', () => {
    const names = new Map([
      ['ds-1', 'Synthetic Maternal Care Outcomes'],
      ['ds-2', 'Community Mental Health Utilisation'],
    ])

    expect(filterAccessRequests(sampleRequests, { status: 'rejected' })[0]?.id).toBe('req-2')
    expect(
      filterAccessRequests(sampleRequests, { purposeCode: 'maternal_health' })[0]?.id,
    ).toBe('req-1')
    expect(filterAccessRequests(sampleRequests, { search: 'mental health' }, names)[0]?.id).toBe(
      'req-2',
    )
    expect(filterAccessRequests(sampleRequests, { search: 'IRB-2026-011' })[0]?.id).toBe('req-1')
  })
})

import { describe, expect, it } from 'vitest'
import { filterConsentRecords, isConsentCurrentlyValid } from '@/lib/consentFilters'
import type { ConsentRecordRow } from '@/types/database'

const sampleConsents: ConsentRecordRow[] = [
  {
    id: 'cr-1',
    organisation_id: 'org-1',
    dataset_id: 'ds-1',
    consent_reference: 'CONSENT-MCH-2026-001',
    permitted_purposes: ['maternal_health', 'public_health_surveillance'],
    prohibited_purposes: ['commercial_product_dev'],
    restrictions_summary: 'Aggregate reporting only.',
    max_duration_days: 180,
    requires_ethics_approval: true,
    effective_date: '2026-01-01',
    expiry_date: '2026-12-31',
    status: 'active',
    withdrawal_status: 'not_withdrawn',
    withdrawal_reason: null,
    withdrawn_at: null,
    created_by: null,
    updated_by: null,
    created_at: '2026-01-01T00:00:00Z',
    updated_at: '2026-01-01T00:00:00Z',
  },
  {
    id: 'cr-2',
    organisation_id: 'org-1',
    dataset_id: 'ds-2',
    consent_reference: 'CONSENT-MH-2026-001',
    permitted_purposes: ['mental_health_outcomes'],
    prohibited_purposes: ['commercial_product_dev'],
    restrictions_summary: 'Withdrawn by advisory board.',
    max_duration_days: 90,
    requires_ethics_approval: true,
    effective_date: '2026-01-01',
    expiry_date: null,
    status: 'active',
    withdrawal_status: 'withdrawn',
    withdrawal_reason: 'Community advisory board revoked consent.',
    withdrawn_at: '2026-06-01T12:00:00Z',
    created_by: null,
    updated_by: null,
    created_at: '2026-01-01T00:00:00Z',
    updated_at: '2026-06-01T12:00:00Z',
  },
]

describe('consentFilters', () => {
  it('accurately evaluates live consent validity against dates, status, and withdrawal state', () => {
    expect(isConsentCurrentlyValid(sampleConsents[0]!, '2026-06-15')).toBe(true)
    expect(isConsentCurrentlyValid(sampleConsents[0]!, '2027-01-01')).toBe(false)
    expect(isConsentCurrentlyValid(sampleConsents[0]!, '2025-12-31')).toBe(false)
    expect(isConsentCurrentlyValid(sampleConsents[1]!, '2026-06-15')).toBe(false)

    expect(
      isConsentCurrentlyValid(
        {
          status: 'active',
          withdrawal_status: 'not_withdrawn',
          effective_date: '2026-01-01',
          expiry_date: null,
        },
        '2026-12-13',
      ),
    ).toBe(true)
  })

  it('filters consent records by dataset, status, withdrawal status, purpose, and search text', () => {
    const names = new Map([
      ['ds-1', 'Synthetic Maternal Care Outcomes'],
      ['ds-2', 'Community Mental Health Utilisation'],
    ])

    expect(filterConsentRecords(sampleConsents, { datasetId: 'ds-1' })).toHaveLength(1)
    expect(filterConsentRecords(sampleConsents, { withdrawalStatus: 'withdrawn' })[0]?.id).toBe(
      'cr-2',
    )
    expect(filterConsentRecords(sampleConsents, { purposeCode: 'maternal_health' })[0]?.id).toBe(
      'cr-1',
    )
    expect(
      filterConsentRecords(sampleConsents, { search: 'mental health' }, names)[0]?.id,
    ).toBe('cr-2')
    expect(filterConsentRecords(sampleConsents, { search: 'CONSENT-MCH-2026' })[0]?.id).toBe(
      'cr-1',
    )
  })
})

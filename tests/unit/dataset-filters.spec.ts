import { describe, expect, it } from 'vitest'
import { filterDatasets, toDomainCode } from '@/lib/datasetFilters'
import type { DatasetRow } from '@/types/database'

const sampleDatasets: DatasetRow[] = [
  {
    id: 'ds-1',
    organisation_id: 'org-1',
    health_domain_id: 'dom-mch',
    name: 'Synthetic Maternal Care Outcomes 2025',
    description: 'Antenatal and postnatal synthetic metadata across clinics.',
    sensitivity_level: 'high',
    data_owner: 'Maternal Health Directorate',
    permitted_purposes: ['maternal_health', 'public_health_surveillance'],
    consent_requirements: 'Requires active maternal consent and IRB ref.',
    status: 'active',
    created_by: null,
    updated_by: null,
    created_at: '2026-12-01T00:00:00Z',
    updated_at: '2026-12-01T00:00:00Z',
  },
  {
    id: 'ds-2',
    organisation_id: 'org-1',
    health_domain_id: 'dom-mh',
    name: 'Community Mental Health Utilisation',
    description: 'Outpatient counselling referrals and wait times.',
    sensitivity_level: 'restricted',
    data_owner: 'Community Mental Health Board',
    permitted_purposes: ['mental_health_outcomes'],
    consent_requirements: 'Strict mental health community consent.',
    status: 'active',
    created_by: null,
    updated_by: null,
    created_at: '2026-12-02T00:00:00Z',
    updated_at: '2026-12-02T00:00:00Z',
  },
  {
    id: 'ds-3',
    organisation_id: 'org-1',
    health_domain_id: 'dom-gch',
    name: 'Draft Pilot Nutrition Survey',
    description: 'Internal pilot metadata awaiting consent approval.',
    sensitivity_level: 'low',
    data_owner: 'Nutrition Team',
    permitted_purposes: ['community_epidemiology'],
    consent_requirements: 'Pending community consent.',
    status: 'draft',
    created_by: null,
    updated_by: null,
    created_at: '2026-12-03T00:00:00Z',
    updated_at: '2026-12-03T00:00:00Z',
  },
]

describe('datasetFilters', () => {
  it('filters by domain, sensitivity, status, and permitted purpose', () => {
    expect(filterDatasets(sampleDatasets, { healthDomainId: 'dom-mch' })).toHaveLength(1)
    expect(filterDatasets(sampleDatasets, { sensitivityLevel: 'restricted' })[0]?.id).toBe('ds-2')
    expect(filterDatasets(sampleDatasets, { status: 'draft' })[0]?.id).toBe('ds-3')
    expect(filterDatasets(sampleDatasets, { purposeCode: 'maternal_health' })[0]?.id).toBe('ds-1')
    expect(filterDatasets(sampleDatasets, { purposeCode: 'commercial_product_dev' })).toHaveLength(0)
  })

  it('searches across name, description, and data owner case-insensitively', () => {
    expect(filterDatasets(sampleDatasets, { search: 'antenatal' })[0]?.id).toBe('ds-1')
    expect(filterDatasets(sampleDatasets, { search: 'MENTAL HEALTH BOARD' })[0]?.id).toBe('ds-2')
    expect(filterDatasets(sampleDatasets, { search: 'nutrition' })[0]?.id).toBe('ds-3')
  })

  it('converts human-readable domain names into valid snake_case codes', () => {
    expect(toDomainCode('Maternal & Child Health')).toBe('maternal_child_health')
    expect(toDomainCode('  Infectious Disease — Surveillance 2026! ')).toBe(
      'infectious_disease_surveillance_2026',
    )
    expect(toDomainCode('---')).toBe('')
  })
})

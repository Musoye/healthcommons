import type { DatasetRow } from '@/types/database'
import type { DatasetStatus, SensitivityLevel } from '@/types/ui'

export interface DatasetFilterCriteria {
  search?: string
  healthDomainId?: string
  sensitivityLevel?: SensitivityLevel | ''
  status?: DatasetStatus | ''
  purposeCode?: string
}

/**
 * Pure, deterministic filter function for dataset listings across both
 * Researcher Catalogue and Governance Dataset Registry views.
 */
export function filterDatasets(
  datasets: DatasetRow[],
  criteria: DatasetFilterCriteria,
): DatasetRow[] {
  const query = (criteria.search ?? '').trim().toLowerCase()

  return datasets.filter((dataset) => {
    if (criteria.healthDomainId && dataset.health_domain_id !== criteria.healthDomainId) {
      return false
    }

    if (criteria.sensitivityLevel && dataset.sensitivity_level !== criteria.sensitivityLevel) {
      return false
    }

    if (criteria.status && dataset.status !== criteria.status) {
      return false
    }

    if (
      criteria.purposeCode &&
      !dataset.permitted_purposes.includes(criteria.purposeCode)
    ) {
      return false
    }

    if (query) {
      const haystack = `${dataset.name} ${dataset.description} ${dataset.data_owner}`.toLowerCase()
      if (!haystack.includes(query)) {
        return false
      }
    }

    return true
  })
}

/**
 * Converts a human-readable health domain name into a valid snake_case code
 * matching the PostgreSQL CHECK constraint `^[a-z0-9]+(?:_[a-z0-9]+)*$`.
 */
export function toDomainCode(name: string): string {
  return name
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
}

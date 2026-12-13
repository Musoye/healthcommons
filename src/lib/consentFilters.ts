import type { ConsentRecordRow } from '@/types/database'
import type { ConsentStatus, WithdrawalStatus } from '@/types/ui'

export interface ConsentFilterCriteria {
  search?: string
  datasetId?: string
  status?: ConsentStatus | ''
  withdrawalStatus?: WithdrawalStatus | ''
  purposeCode?: string
}

/**
 * Evaluates whether a consent record is currently effective on a given ISO date
 * (YYYY-MM-DD), mirroring Policy Rule C5_CONSENT_ACTIVE.
 */
export function isConsentCurrentlyValid(
  record: Pick<
    ConsentRecordRow,
    'status' | 'withdrawal_status' | 'effective_date' | 'expiry_date'
  >,
  referenceIsoDate?: string,
): boolean {
  const today = referenceIsoDate ?? new Date().toISOString().slice(0, 10)
  if (record.status !== 'active') return false
  if (record.withdrawal_status !== 'not_withdrawn') return false
  if (record.effective_date > today) return false
  if (record.expiry_date && record.expiry_date < today) return false
  return true
}

export function filterConsentRecords(
  records: ConsentRecordRow[],
  criteria: ConsentFilterCriteria,
  datasetNamesById?: Map<string, string>,
): ConsentRecordRow[] {
  const query = (criteria.search ?? '').trim().toLowerCase()

  return records.filter((record) => {
    if (criteria.datasetId && record.dataset_id !== criteria.datasetId) {
      return false
    }

    if (criteria.status && record.status !== criteria.status) {
      return false
    }

    if (criteria.withdrawalStatus && record.withdrawal_status !== criteria.withdrawalStatus) {
      return false
    }

    if (
      criteria.purposeCode &&
      !record.permitted_purposes.includes(criteria.purposeCode)
    ) {
      return false
    }

    if (query) {
      const datasetName = datasetNamesById?.get(record.dataset_id) ?? ''
      const haystack = [
        record.consent_reference,
        record.restrictions_summary ?? '',
        record.withdrawal_reason ?? '',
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

export type UserRole = 'org_admin' | 'governance_reviewer' | 'researcher'

export type DatasetStatus = 'draft' | 'active' | 'suspended' | 'archived'
export type SensitivityLevel = 'low' | 'moderate' | 'high' | 'restricted'
export type ConsentStatus = 'pending' | 'active' | 'expired' | 'suspended'
export type WithdrawalStatus = 'not_withdrawn' | 'partially_withdrawn' | 'withdrawn'
export type RequestStatus =
  | 'pending'
  | 'under_review'
  | 'approved'
  | 'rejected'
  | 'revoked'
  | 'expired'
  | 'withdrawn'
export type PolicyDecision = 'ALLOW' | 'DENY'

export type BadgeTone = 'neutral' | 'info' | 'success' | 'warning' | 'danger'

export interface TableColumn<T = Record<string, unknown>> {
  key: string
  label: string
  align?: 'left' | 'center' | 'right'
  widthClass?: string
  cellClass?: string
  accessor?: (row: T) => string | number | null | undefined
}

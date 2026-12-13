import type {
  ConsentStatus,
  DatasetStatus,
  PolicyDecision,
  RequestStatus,
  SensitivityLevel,
  UserRole,
  WithdrawalStatus,
} from './ui'
import type {
  PolicyConditionResult,
  PolicyEvaluationContext,
  PolicyEvaluationResult,
  PolicyRuleSpec,
} from './policy'

export type AccountStatus = 'active' | 'suspended'

export type ReviewDecisionType =
  | 'recommend_approve'
  | 'recommend_reject'
  | 'request_changes'
  | 'approved'
  | 'rejected'
  | 'revoked'

export type AuditEntityType =
  | 'dataset'
  | 'consent_record'
  | 'access_request'
  | 'review_decision'
  | 'policy_evaluation'
  | 'profile'

export type OrganisationRow = {
  id: string
  name: string
  slug: string
  description: string | null
  is_default: boolean
  created_at: string
  updated_at: string
}

export type ProfileRow = {
  id: string
  organisation_id: string
  email: string
  full_name: string
  affiliation: string | null
  job_title: string | null
  role: UserRole
  can_final_approve: boolean
  account_status: AccountStatus
  created_at: string
  updated_at: string
}

export type HealthDomainRow = {
  id: string
  organisation_id: string
  code: string
  name: string
  description: string | null
  is_active: boolean
  created_at: string
  updated_at: string
}

export type ResearchPurposeRow = {
  code: string
  label: string
  description: string
  is_commercial: boolean
  is_active: boolean
  created_at: string
}

export type DatasetRow = {
  id: string
  organisation_id: string
  health_domain_id: string
  name: string
  description: string
  sensitivity_level: SensitivityLevel
  data_owner: string
  permitted_purposes: string[]
  consent_requirements: string
  status: DatasetStatus
  created_by: string | null
  updated_by: string | null
  created_at: string
  updated_at: string
}

export type ConsentRecordRow = {
  id: string
  organisation_id: string
  dataset_id: string
  consent_reference: string
  permitted_purposes: string[]
  prohibited_purposes: string[]
  restrictions_summary: string | null
  max_duration_days: number | null
  requires_ethics_approval: boolean
  effective_date: string
  expiry_date: string | null
  status: ConsentStatus
  withdrawal_status: WithdrawalStatus
  withdrawal_reason: string | null
  withdrawn_at: string | null
  created_by: string | null
  updated_by: string | null
  created_at: string
  updated_at: string
}

export type AccessRequestRow = {
  id: string
  organisation_id: string
  dataset_id: string
  requester_id: string
  project_title: string
  project_summary: string
  intended_purpose: string
  purpose_justification: string
  requested_data_scope: string
  duration_days: number
  ethics_approval_ref: string | null
  status: RequestStatus
  decision_summary: string | null
  decided_by: string | null
  decided_at: string | null
  approved_expires_at: string | null
  created_at: string
  updated_at: string
}

export type PolicyVersionRow = {
  version: string
  name: string
  description: string
  rules_spec: PolicyRuleSpec[]
  is_active: boolean
  created_at: string
}

export type PolicyEvaluationRow = {
  id: string
  organisation_id: string
  request_id: string
  policy_version: string
  evaluation_context: PolicyEvaluationContext
  decision: PolicyDecision
  reason: string
  passed_conditions: PolicyConditionResult[]
  failed_conditions: PolicyConditionResult[]
  evaluated_by: string | null
  evaluated_at: string
}

export type ReviewDecisionRow = {
  id: string
  organisation_id: string
  request_id: string
  reviewer_id: string
  decision_type: ReviewDecisionType
  rationale: string
  policy_evaluation_id: string | null
  created_at: string
}

export type AuditLogRow = {
  id: string
  organisation_id: string
  actor_id: string | null
  actor_role: string
  action: string
  entity_type: AuditEntityType
  entity_id: string
  summary: string
  details: Record<string, unknown>
  created_at: string
}

export type DatasetConsentSummary = {
  has_active_consent: boolean
  active_consent_count: number
  covered_purposes: string[]
  max_duration_days: number | null
  requires_ethics_approval: boolean
  earliest_expiry_date: string | null
}

export type FinalizeAccessRequestResult = {
  applied: boolean
  blocked_by_policy: boolean
  message: string
  request: AccessRequestRow
  decision?: ReviewDecisionRow
  evaluation: PolicyEvaluationResult
}

/**
 * Strongly typed Supabase public schema contract compatible with
 * @supabase/postgrest-js GenericSchema.
 */
export type Database = {
  public: {
    Tables: {
      organisations: {
        Row: OrganisationRow
        Insert: Omit<OrganisationRow, 'id' | 'created_at' | 'updated_at'> & {
          id?: string
        }
        Update: Partial<Pick<OrganisationRow, 'name' | 'description'>>
        Relationships: []
      }
      profiles: {
        Row: ProfileRow
        Insert: Omit<ProfileRow, 'created_at' | 'updated_at'>
        Update: Partial<Pick<ProfileRow, 'full_name' | 'affiliation' | 'job_title'>>
        Relationships: []
      }
      health_domains: {
        Row: HealthDomainRow
        Insert: Omit<HealthDomainRow, 'id' | 'created_at' | 'updated_at' | 'is_active'> & {
          id?: string
          is_active?: boolean
        }
        Update: Partial<Pick<HealthDomainRow, 'name' | 'description' | 'is_active'>>
        Relationships: []
      }
      research_purposes: {
        Row: ResearchPurposeRow
        Insert: Omit<ResearchPurposeRow, 'created_at'>
        Update: Partial<Pick<ResearchPurposeRow, 'label' | 'description' | 'is_active'>>
        Relationships: []
      }
      datasets: {
        Row: DatasetRow
        Insert: Omit<DatasetRow, 'id' | 'created_at' | 'updated_at' | 'updated_by'> & {
          id?: string
          updated_by?: string | null
        }
        Update: Partial<
          Omit<DatasetRow, 'id' | 'organisation_id' | 'created_by' | 'created_at' | 'updated_at'>
        >
        Relationships: []
      }
      consent_records: {
        Row: ConsentRecordRow
        Insert: Omit<
          ConsentRecordRow,
          'id' | 'created_at' | 'updated_at' | 'updated_by' | 'withdrawn_at'
        > & {
          id?: string
          updated_by?: string | null
          withdrawn_at?: string | null
        }
        Update: Partial<
          Omit<
            ConsentRecordRow,
            'id' | 'organisation_id' | 'created_by' | 'created_at' | 'updated_at'
          >
        >
        Relationships: []
      }
      access_requests: {
        Row: AccessRequestRow
        Insert: Record<string, never>
        Update: Record<string, never>
        Relationships: []
      }
      policy_versions: {
        Row: PolicyVersionRow
        Insert: Record<string, never>
        Update: Record<string, never>
        Relationships: []
      }
      policy_evaluations: {
        Row: PolicyEvaluationRow
        Insert: Record<string, never>
        Update: Record<string, never>
        Relationships: []
      }
      review_decisions: {
        Row: ReviewDecisionRow
        Insert: Record<string, never>
        Update: Record<string, never>
        Relationships: []
      }
      audit_logs: {
        Row: AuditLogRow
        Insert: Record<string, never>
        Update: Record<string, never>
        Relationships: []
      }
    }
    Views: Record<string, never>
    Functions: {
      update_member_governance_role: {
        Args: {
          p_target_user_id: string
          p_new_role: UserRole
          p_can_final_approve?: boolean
        }
        Returns: ProfileRow
      }
      get_dataset_consent_summary: {
        Args: {
          p_dataset_id: string
        }
        Returns: DatasetConsentSummary
      }
      submit_access_request: {
        Args: {
          p_dataset_id: string
          p_project_title: string
          p_project_summary: string
          p_intended_purpose: string
          p_purpose_justification: string
          p_requested_data_scope: string
          p_duration_days: number
          p_ethics_approval_ref?: string | null
        }
        Returns: AccessRequestRow
      }
      withdraw_access_request: {
        Args: {
          p_request_id: string
          p_reason?: string | null
        }
        Returns: AccessRequestRow
      }
      evaluate_access_policy: {
        Args: {
          p_request_id: string
          p_context?: PolicyEvaluationContext
        }
        Returns: PolicyEvaluationResult
      }
      start_request_review: {
        Args: {
          p_request_id: string
        }
        Returns: AccessRequestRow
      }
      record_review_recommendation: {
        Args: {
          p_request_id: string
          p_decision_type: 'recommend_approve' | 'recommend_reject' | 'request_changes'
          p_rationale: string
        }
        Returns: ReviewDecisionRow
      }
      finalize_access_request: {
        Args: {
          p_request_id: string
          p_action: 'approved' | 'rejected' | 'revoked'
          p_rationale: string
        }
        Returns: FinalizeAccessRequestResult
      }
    }
    Enums: Record<string, never>
    CompositeTypes: Record<string, never>
  }
}

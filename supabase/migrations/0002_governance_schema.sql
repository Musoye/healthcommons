-- ============================================================================
-- HealthCommons Migration 0002: Governance, Policy & Audit Schema
-- Tables: consent_records, access_requests, policy_versions,
--         policy_evaluations, review_decisions, audit_logs
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 6. consent_records (synthetic governance consent agreements per dataset)
-- ----------------------------------------------------------------------------
CREATE TABLE public.consent_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  dataset_id uuid NOT NULL REFERENCES public.datasets(id) ON DELETE RESTRICT,
  consent_reference text NOT NULL CHECK (char_length(btrim(consent_reference)) >= 3),
  permitted_purposes text[] NOT NULL
    CHECK (cardinality(permitted_purposes) >= 1),
  prohibited_purposes text[] NOT NULL DEFAULT '{}',
  restrictions_summary text,
  max_duration_days integer
    CHECK (max_duration_days IS NULL OR max_duration_days > 0),
  requires_ethics_approval boolean NOT NULL DEFAULT false,
  effective_date date NOT NULL,
  expiry_date date,
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('pending', 'active', 'expired', 'suspended')),
  withdrawal_status text NOT NULL DEFAULT 'not_withdrawn'
    CHECK (withdrawal_status IN ('not_withdrawn', 'partially_withdrawn', 'withdrawn')),
  withdrawal_reason text,
  withdrawn_at timestamptz,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_consent_records_org_ref UNIQUE (organisation_id, consent_reference),
  CONSTRAINT chk_consent_dates CHECK (expiry_date IS NULL OR expiry_date >= effective_date),
  CONSTRAINT chk_consent_withdrawal_reason CHECK (
    withdrawal_status <> 'withdrawn'
    OR char_length(btrim(coalesce(withdrawal_reason, ''))) >= 5
  )
);

CREATE INDEX idx_consents_dataset_active
  ON public.consent_records USING btree (dataset_id, status, withdrawal_status);

CREATE INDEX idx_consents_org_id
  ON public.consent_records USING btree (organisation_id);

CREATE TRIGGER trg_consent_records_updated_at
  BEFORE UPDATE ON public.consent_records
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Validate consent dataset org alignment, purpose codes, and withdrawal timestamp
CREATE OR REPLACE FUNCTION public.validate_consent_record_integrity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_dataset_org uuid;
  v_invalid_purpose text;
BEGIN
  SELECT d.organisation_id
    INTO v_dataset_org
    FROM public.datasets d
   WHERE d.id = NEW.dataset_id;

  IF v_dataset_org IS NULL OR v_dataset_org <> NEW.organisation_id THEN
    RAISE EXCEPTION 'Consent record dataset does not belong to this organisation.'
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF NEW.permitted_purposes && NEW.prohibited_purposes THEN
    RAISE EXCEPTION 'A purpose cannot be both permitted and prohibited in the same consent record.'
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT p
    INTO v_invalid_purpose
    FROM unnest(NEW.permitted_purposes || NEW.prohibited_purposes) AS p
   WHERE NOT EXISTS (
     SELECT 1 FROM public.research_purposes rp WHERE rp.code = p
   )
   LIMIT 1;

  IF v_invalid_purpose IS NOT NULL THEN
    RAISE EXCEPTION 'Unknown research purpose code in consent record: %', v_invalid_purpose
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.withdrawal_status = 'withdrawn' AND NEW.withdrawn_at IS NULL THEN
    NEW.withdrawn_at := pg_catalog.now();
  ELSIF NEW.withdrawal_status = 'not_withdrawn' THEN
    NEW.withdrawn_at := NULL;
    NEW.withdrawal_reason := NULL;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_consent_records_validate_integrity
  BEFORE INSERT OR UPDATE ON public.consent_records
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_consent_record_integrity();

-- ----------------------------------------------------------------------------
-- 7. access_requests (researcher requests for dataset access)
-- ----------------------------------------------------------------------------
CREATE TABLE public.access_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  dataset_id uuid NOT NULL REFERENCES public.datasets(id) ON DELETE RESTRICT,
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  project_title text NOT NULL CHECK (char_length(btrim(project_title)) >= 5),
  project_summary text NOT NULL CHECK (char_length(btrim(project_summary)) >= 20),
  intended_purpose text NOT NULL REFERENCES public.research_purposes(code) ON DELETE RESTRICT,
  purpose_justification text NOT NULL CHECK (char_length(btrim(purpose_justification)) >= 20),
  requested_data_scope text NOT NULL CHECK (char_length(btrim(requested_data_scope)) >= 10),
  duration_days integer NOT NULL CHECK (duration_days BETWEEN 1 AND 730),
  ethics_approval_ref text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN (
      'pending',
      'under_review',
      'approved',
      'rejected',
      'revoked',
      'expired',
      'withdrawn'
    )),
  decision_summary text,
  decided_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  decided_at timestamptz,
  approved_expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_requests_org_status
  ON public.access_requests USING btree (organisation_id, status, created_at DESC);

CREATE INDEX idx_requests_requester
  ON public.access_requests USING btree (requester_id, created_at DESC);

CREATE INDEX idx_requests_dataset
  ON public.access_requests USING btree (dataset_id);

CREATE TRIGGER trg_access_requests_updated_at
  BEFORE UPDATE ON public.access_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 8. policy_versions (versioned policy rule specifications)
-- ----------------------------------------------------------------------------
CREATE TABLE public.policy_versions (
  version text PRIMARY KEY,
  name text NOT NULL,
  description text NOT NULL,
  rules_spec jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 9. policy_evaluations (immutable snapshots of policy engine runs)
-- ----------------------------------------------------------------------------
CREATE TABLE public.policy_evaluations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  request_id uuid NOT NULL REFERENCES public.access_requests(id) ON DELETE CASCADE,
  policy_version text NOT NULL REFERENCES public.policy_versions(version) ON DELETE RESTRICT,
  evaluation_context text NOT NULL
    CHECK (evaluation_context IN ('pre_check', 'review_check', 'approval_gate', 'access_check')),
  decision text NOT NULL CHECK (decision IN ('ALLOW', 'DENY')),
  reason text NOT NULL,
  passed_conditions jsonb NOT NULL DEFAULT '[]'::jsonb,
  failed_conditions jsonb NOT NULL DEFAULT '[]'::jsonb,
  evaluated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  evaluated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_policy_evals_request
  ON public.policy_evaluations USING btree (request_id, evaluated_at DESC);

CREATE INDEX idx_policy_evals_org
  ON public.policy_evaluations USING btree (organisation_id, evaluated_at DESC);

-- ----------------------------------------------------------------------------
-- 10. review_decisions (chronological recommendations & final decisions)
-- ----------------------------------------------------------------------------
CREATE TABLE public.review_decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  request_id uuid NOT NULL REFERENCES public.access_requests(id) ON DELETE CASCADE,
  reviewer_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  decision_type text NOT NULL
    CHECK (decision_type IN (
      'recommend_approve',
      'recommend_reject',
      'request_changes',
      'approved',
      'rejected',
      'revoked'
    )),
  rationale text NOT NULL CHECK (char_length(btrim(rationale)) >= 10),
  policy_evaluation_id uuid REFERENCES public.policy_evaluations(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_review_decisions_request
  ON public.review_decisions USING btree (request_id, created_at DESC);

CREATE INDEX idx_review_decisions_org
  ON public.review_decisions USING btree (organisation_id, created_at DESC);

-- ----------------------------------------------------------------------------
-- 11. audit_logs (append-only, tamper-resistant governance ledger)
-- ----------------------------------------------------------------------------
CREATE TABLE public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_role text NOT NULL,
  action text NOT NULL,
  entity_type text NOT NULL
    CHECK (entity_type IN (
      'dataset',
      'consent_record',
      'access_request',
      'review_decision',
      'policy_evaluation',
      'profile'
    )),
  entity_id uuid NOT NULL,
  summary text NOT NULL,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_org_created
  ON public.audit_logs USING btree (organisation_id, created_at DESC);

CREATE INDEX idx_audit_entity
  ON public.audit_logs USING btree (entity_type, entity_id);

CREATE INDEX idx_audit_action
  ON public.audit_logs USING btree (organisation_id, action);

CREATE INDEX idx_audit_actor
  ON public.audit_logs USING btree (actor_id, created_at DESC);

-- Defense-in-depth immutability enforcement for audit_logs
REVOKE UPDATE, DELETE, TRUNCATE ON public.audit_logs FROM authenticated, anon;

CREATE OR REPLACE FUNCTION public.prevent_audit_log_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Audit records are immutable and cannot be modified or deleted.'
    USING ERRCODE = 'insufficient_privilege';
END;
$$;

CREATE TRIGGER trg_audit_logs_immutable
  BEFORE UPDATE OR DELETE ON public.audit_logs
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_audit_log_mutation();

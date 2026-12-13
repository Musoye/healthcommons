-- ============================================================================
-- HealthCommons Migration 0003: Security Helpers, Auth Triggers & RLS Policies
-- Aligns with Supabase RLS best practices:
--   - All auth.uid() and helper calls wrapped in (SELECT ...) for initplan caching
--   - SECURITY DEFINER helpers marked STABLE with SET search_path = ''
--   - RLS enabled on all 11 public tables
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. SECURITY DEFINER RLS Helper Functions
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.current_user_org_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.organisation_id
    FROM public.profiles p
   WHERE p.id = (SELECT auth.uid())
   LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.role
    FROM public.profiles p
   WHERE p.id = (SELECT auth.uid())
   LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_user_can_approve()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(
    (
      SELECT (p.role = 'org_admin' OR (p.role = 'governance_reviewer' AND p.can_final_approve))
             AND p.account_status = 'active'
        FROM public.profiles p
       WHERE p.id = (SELECT auth.uid())
       LIMIT 1
    ),
    false
  );
$$;

CREATE OR REPLACE FUNCTION public.is_org_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(
    (
      SELECT p.role = 'org_admin' AND p.account_status = 'active'
        FROM public.profiles p
       WHERE p.id = (SELECT auth.uid())
       LIMIT 1
    ),
    false
  );
$$;

CREATE OR REPLACE FUNCTION public.is_governance_staff()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(
    (
      SELECT p.role IN ('org_admin', 'governance_reviewer')
             AND p.account_status = 'active'
        FROM public.profiles p
       WHERE p.id = (SELECT auth.uid())
       LIMIT 1
    ),
    false
  );
$$;

-- ----------------------------------------------------------------------------
-- 2. Auth Signup Trigger (Always Assigns Least-Privilege 'researcher' Role)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_default_org_id uuid;
  v_full_name text;
  v_affiliation text;
BEGIN
  SELECT o.id
    INTO v_default_org_id
    FROM public.organisations o
   WHERE o.is_default = true
   LIMIT 1;

  IF v_default_org_id IS NULL THEN
    RAISE EXCEPTION 'No default organisation configured. Run supabase/seed.sql first.';
  END IF;

  v_full_name := NULLIF(btrim(coalesce(NEW.raw_user_meta_data ->> 'full_name', '')), '');
  IF v_full_name IS NULL OR char_length(v_full_name) < 2 THEN
    v_full_name := split_part(coalesce(NEW.email, 'User'), '@', 1);
  END IF;
  IF char_length(v_full_name) < 2 THEN
    v_full_name := 'HealthCommons User';
  END IF;

  v_affiliation := NULLIF(btrim(coalesce(NEW.raw_user_meta_data ->> 'affiliation', '')), '');

  -- Intentionally ignores any client-supplied role/authority metadata
  INSERT INTO public.profiles (
    id,
    organisation_id,
    email,
    full_name,
    affiliation,
    role,
    can_final_approve,
    account_status
  )
  VALUES (
    NEW.id,
    v_default_org_id,
    coalesce(NEW.email, ''),
    v_full_name,
    v_affiliation,
    'researcher',
    false,
    'active'
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ----------------------------------------------------------------------------
-- 3. Guard Privileged Profile Columns Against Direct Client Updates
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_profile_privileged_columns()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_session_role text := pg_catalog.current_setting('role', true);
  v_privileged_flag text := pg_catalog.current_setting('healthcommons.allow_privileged_profile_update', true);
BEGIN
  IF v_session_role IN ('authenticated', 'anon')
     AND coalesce(v_privileged_flag, 'false') <> 'true' THEN
    IF NEW.role IS DISTINCT FROM OLD.role
       OR NEW.organisation_id IS DISTINCT FROM OLD.organisation_id
       OR NEW.can_final_approve IS DISTINCT FROM OLD.can_final_approve
       OR NEW.account_status IS DISTINCT FROM OLD.account_status
       OR NEW.email IS DISTINCT FROM OLD.email THEN
      RAISE EXCEPTION 'Modifying role, organisation, authority, or account status directly is not permitted.'
        USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_profiles_guard_privileged
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_profile_privileged_columns();

-- ----------------------------------------------------------------------------
-- 4. Enable Row Level Security on All 11 Public Tables
-- ----------------------------------------------------------------------------
ALTER TABLE public.organisations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.health_domains ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.research_purposes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.datasets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.consent_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.access_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.policy_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.policy_evaluations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.review_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- 5. RLS Policies
-- ----------------------------------------------------------------------------

-- organisations
CREATE POLICY "Members can read own organisation"
  ON public.organisations
  FOR SELECT
  TO authenticated
  USING (id = (SELECT public.current_user_org_id()));

CREATE POLICY "Org admins can update own organisation"
  ON public.organisations
  FOR UPDATE
  TO authenticated
  USING (
    id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  )
  WITH CHECK (
    id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  );

-- profiles
CREATE POLICY "Users can read own profile or governance staff read org profiles"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (
    id = (SELECT auth.uid())
    OR (
      organisation_id = (SELECT public.current_user_org_id())
      AND (SELECT public.is_governance_staff())
    )
  );

CREATE POLICY "Users can update own non-privileged profile fields"
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (id = (SELECT auth.uid()))
  WITH CHECK (
    id = (SELECT auth.uid())
    AND organisation_id = (SELECT public.current_user_org_id())
  );

-- health_domains
CREATE POLICY "Org members can read health domains"
  ON public.health_domains
  FOR SELECT
  TO authenticated
  USING (organisation_id = (SELECT public.current_user_org_id()));

CREATE POLICY "Org admins can insert health domains"
  ON public.health_domains
  FOR INSERT
  TO authenticated
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  );

CREATE POLICY "Org admins can update health domains"
  ON public.health_domains
  FOR UPDATE
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  )
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  );

-- research_purposes (global controlled vocabulary, read-only for authenticated users)
CREATE POLICY "Authenticated users can read research purposes"
  ON public.research_purposes
  FOR SELECT
  TO authenticated
  USING (true);

-- datasets
CREATE POLICY "Active datasets visible to org members; all statuses to governance staff"
  ON public.datasets
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (
      status = 'active'
      OR (SELECT public.is_governance_staff())
    )
  );

CREATE POLICY "Org admins can create datasets"
  ON public.datasets
  FOR INSERT
  TO authenticated
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
    AND created_by = (SELECT auth.uid())
  );

CREATE POLICY "Org admins can update datasets"
  ON public.datasets
  FOR UPDATE
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  )
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  );

-- consent_records (governance staff read; org_admin write; researchers use safe summary RPC)
CREATE POLICY "Governance staff can read org consent records"
  ON public.consent_records
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_governance_staff())
  );

CREATE POLICY "Org admins can create consent records"
  ON public.consent_records
  FOR INSERT
  TO authenticated
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
    AND created_by = (SELECT auth.uid())
  );

CREATE POLICY "Org admins can update consent records"
  ON public.consent_records
  FOR UPDATE
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  )
  WITH CHECK (
    organisation_id = (SELECT public.current_user_org_id())
    AND (SELECT public.is_org_admin())
  );

-- access_requests (direct INSERT/UPDATE intentionally omitted; handled via SECURITY DEFINER RPCs)
CREATE POLICY "Requesters read own requests and governance staff read org requests"
  ON public.access_requests
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (
      requester_id = (SELECT auth.uid())
      OR (SELECT public.is_governance_staff())
    )
  );

-- policy_versions
CREATE POLICY "Authenticated users can read policy versions"
  ON public.policy_versions
  FOR SELECT
  TO authenticated
  USING (true);

-- policy_evaluations (written only via evaluate_access_policy RPC)
CREATE POLICY "Governance staff and request owners can read policy evaluations"
  ON public.policy_evaluations
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (
      (SELECT public.is_governance_staff())
      OR EXISTS (
        SELECT 1
          FROM public.access_requests ar
         WHERE ar.id = policy_evaluations.request_id
           AND ar.requester_id = (SELECT auth.uid())
      )
    )
  );

-- review_decisions (written only via governance RPCs)
CREATE POLICY "Governance staff and request owners can read review decisions"
  ON public.review_decisions
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (
      (SELECT public.is_governance_staff())
      OR EXISTS (
        SELECT 1
          FROM public.access_requests ar
         WHERE ar.id = review_decisions.request_id
           AND ar.requester_id = (SELECT auth.uid())
      )
    )
  );

-- audit_logs (append-only via triggers/RPCs; no client INSERT/UPDATE/DELETE policies)
CREATE POLICY "Scoped audit log visibility by role"
  ON public.audit_logs
  FOR SELECT
  TO authenticated
  USING (
    organisation_id = (SELECT public.current_user_org_id())
    AND (
      (SELECT public.is_org_admin())
      OR (
        (SELECT public.current_user_role()) = 'governance_reviewer'
        AND entity_type <> 'profile'
      )
      OR actor_id = (SELECT auth.uid())
      OR (
        entity_type = 'access_request'
        AND EXISTS (
          SELECT 1
            FROM public.access_requests ar
           WHERE ar.id = audit_logs.entity_id
             AND ar.requester_id = (SELECT auth.uid())
        )
      )
    )
  );

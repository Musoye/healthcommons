-- ============================================================================
-- HealthCommons Migration 0005: Safe Researcher Consent Summary RPC
-- Exposes high-level active consent coverage for a dataset (has active consent,
-- covered purposes, duration cap, ethics requirement, earliest expiry) without
-- exposing internal consent_records rows or withdrawal governance notes.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_dataset_consent_summary(
  p_dataset_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_org_id uuid;
  v_is_staff boolean;
  v_dataset_exists boolean;
  v_active_count integer := 0;
  v_covered_purposes text[] := '{}'::text[];
  v_has_uncapped boolean := false;
  v_max_duration integer := NULL;
  v_requires_ethics boolean := false;
  v_earliest_expiry date := NULL;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  v_actor_org_id := public.current_user_org_id();
  v_is_staff := public.is_governance_staff();

  SELECT EXISTS (
    SELECT 1
      FROM public.datasets d
     WHERE d.id = p_dataset_id
       AND d.organisation_id = v_actor_org_id
       AND (d.status = 'active' OR v_is_staff)
  ) INTO v_dataset_exists;

  IF NOT v_dataset_exists THEN
    RAISE EXCEPTION 'Dataset not found or not accessible.'
      USING ERRCODE = 'no_data_found';
  END IF;

  WITH live_consents AS (
    SELECT cr.*
      FROM public.consent_records cr
     WHERE cr.dataset_id = p_dataset_id
       AND cr.organisation_id = v_actor_org_id
       AND cr.status = 'active'
       AND cr.withdrawal_status = 'not_withdrawn'
       AND cr.effective_date <= CURRENT_DATE
       AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE)
  ),
  effective_purposes AS (
    SELECT DISTINCT p AS purpose_code
      FROM live_consents lc
      CROSS JOIN LATERAL unnest(lc.permitted_purposes) AS p
     WHERE NOT (p = ANY(lc.prohibited_purposes))
  )
  SELECT
    (SELECT count(*)::integer FROM live_consents),
    coalesce((SELECT array_agg(purpose_code ORDER BY purpose_code) FROM effective_purposes), '{}'::text[]),
    coalesce((SELECT bool_or(max_duration_days IS NULL) FROM live_consents), false),
    (SELECT max(max_duration_days) FROM live_consents),
    coalesce((SELECT bool_or(requires_ethics_approval) FROM live_consents), false),
    (SELECT min(expiry_date) FROM live_consents WHERE expiry_date IS NOT NULL)
  INTO
    v_active_count,
    v_covered_purposes,
    v_has_uncapped,
    v_max_duration,
    v_requires_ethics,
    v_earliest_expiry;

  RETURN jsonb_build_object(
    'has_active_consent', v_active_count > 0,
    'active_consent_count', v_active_count,
    'covered_purposes', to_jsonb(v_covered_purposes),
    'max_duration_days', CASE WHEN v_has_uncapped THEN NULL ELSE v_max_duration END,
    'requires_ethics_approval', v_requires_ethics,
    'earliest_expiry_date', v_earliest_expiry
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_dataset_consent_summary(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_dataset_consent_summary(uuid) TO authenticated;

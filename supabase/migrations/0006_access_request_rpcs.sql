-- ============================================================================
-- HealthCommons Migration 0006: Research Access Request RPCs
-- Enforces server-side submission and pending-only withdrawal with immutable
-- audit logging. Direct client INSERT/UPDATE on access_requests remains denied.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.submit_access_request(
  p_dataset_id uuid,
  p_project_title text,
  p_project_summary text,
  p_intended_purpose text,
  p_purpose_justification text,
  p_requested_data_scope text,
  p_duration_days integer,
  p_ethics_approval_ref text DEFAULT NULL
)
RETURNS public.access_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor public.profiles;
  v_dataset public.datasets;
  v_purpose_valid boolean;
  v_created public.access_requests;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_actor
    FROM public.profiles p
   WHERE p.id = v_actor_id;

  IF NOT FOUND OR v_actor.account_status <> 'active' THEN
    RAISE EXCEPTION 'Active user account required to submit an access request.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF v_actor.role <> 'researcher' THEN
    RAISE EXCEPTION 'Only accounts with the researcher role may submit research access requests.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_dataset
    FROM public.datasets d
   WHERE d.id = p_dataset_id
     AND d.organisation_id = v_actor.organisation_id
     AND d.status = 'active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Selected dataset is not active or not accessible in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  SELECT EXISTS (
    SELECT 1
      FROM public.research_purposes rp
     WHERE rp.code = p_intended_purpose
       AND rp.is_active = true
  ) INTO v_purpose_valid;

  IF NOT v_purpose_valid THEN
    RAISE EXCEPTION 'Invalid or inactive research purpose code: %', p_intended_purpose
      USING ERRCODE = 'check_violation';
  END IF;

  INSERT INTO public.access_requests (
    organisation_id,
    dataset_id,
    requester_id,
    project_title,
    project_summary,
    intended_purpose,
    purpose_justification,
    requested_data_scope,
    duration_days,
    ethics_approval_ref,
    status
  )
  VALUES (
    v_actor.organisation_id,
    v_dataset.id,
    v_actor.id,
    btrim(p_project_title),
    btrim(p_project_summary),
    p_intended_purpose,
    btrim(p_purpose_justification),
    btrim(p_requested_data_scope),
    p_duration_days,
    NULLIF(btrim(coalesce(p_ethics_approval_ref, '')), ''),
    'pending'
  )
  RETURNING * INTO v_created;

  INSERT INTO public.audit_logs (
    organisation_id,
    actor_id,
    actor_role,
    action,
    entity_type,
    entity_id,
    summary,
    details
  )
  VALUES (
    v_actor.organisation_id,
    v_actor.id,
    v_actor.role,
    'request.submitted',
    'access_request',
    v_created.id,
    format(
      'Submitted research access request "%s" for dataset "%s" (purpose: %s).',
      v_created.project_title,
      v_dataset.name,
      v_created.intended_purpose
    ),
    jsonb_build_object(
      'dataset_id', v_dataset.id,
      'dataset_name', v_dataset.name,
      'intended_purpose', v_created.intended_purpose,
      'duration_days', v_created.duration_days,
      'ethics_approval_ref', v_created.ethics_approval_ref
    )
  );

  RETURN v_created;
END;
$$;

CREATE OR REPLACE FUNCTION public.withdraw_access_request(
  p_request_id uuid,
  p_reason text DEFAULT NULL
)
RETURNS public.access_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_role text;
  v_req public.access_requests;
  v_updated public.access_requests;
  v_effective_reason text;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT p.role
    INTO v_actor_role
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active';

  IF v_actor_role IS NULL THEN
    RAISE EXCEPTION 'Active user account required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_req
    FROM public.access_requests ar
   WHERE ar.id = p_request_id
     AND ar.requester_id = v_actor_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Access request not found or not owned by your account.'
      USING ERRCODE = 'no_data_found';
  END IF;

  IF v_req.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending access requests may be withdrawn by the requester (current status: %).', v_req.status
      USING ERRCODE = 'check_violation';
  END IF;

  v_effective_reason := coalesce(
    NULLIF(btrim(coalesce(p_reason, '')), ''),
    'Withdrawn by requester prior to governance review.'
  );

  UPDATE public.access_requests
     SET status = 'withdrawn',
         decision_summary = v_effective_reason,
         decided_by = v_actor_id,
         decided_at = pg_catalog.now()
   WHERE id = v_req.id
  RETURNING * INTO v_updated;

  INSERT INTO public.audit_logs (
    organisation_id,
    actor_id,
    actor_role,
    action,
    entity_type,
    entity_id,
    summary,
    details
  )
  VALUES (
    v_updated.organisation_id,
    v_actor_id,
    v_actor_role,
    'request.withdrawn',
    'access_request',
    v_updated.id,
    format('Requester withdrew pending access request "%s".', v_updated.project_title),
    jsonb_build_object(
      'previous_status', v_req.status,
      'new_status', v_updated.status,
      'reason', v_effective_reason
    )
  );

  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_access_request(uuid, text, text, text, text, text, integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_access_request(uuid, text, text, text, text, text, integer, text) TO authenticated;

REVOKE ALL ON FUNCTION public.withdraw_access_request(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.withdraw_access_request(uuid, text) TO authenticated;

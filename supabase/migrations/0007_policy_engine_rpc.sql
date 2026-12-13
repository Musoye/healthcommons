-- ============================================================================
-- HealthCommons Migration 0007: Consent-Aware Policy Evaluation Engine
-- Policy Version: cpbac-v1.0.0
-- Evaluates 9 deterministic rules (C1–C8 for review/approval, + C9 for live
-- access_check), persists immutable policy_evaluations snapshots, and writes
-- immutable audit_logs records (policy.evaluated / access.allowed / access.denied).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.evaluate_access_policy(
  p_request_id uuid,
  p_context text DEFAULT 'review_check'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_policy_version CONSTANT text := 'cpbac-v1.0.0';
  v_actor_id uuid := (SELECT auth.uid());
  v_actor public.profiles;
  v_req public.access_requests;
  v_requester public.profiles;
  v_dataset public.datasets;

  v_passed jsonb := '[]'::jsonb;
  v_failed jsonb := '[]'::jsonb;

  v_active_consent_count integer := 0;
  v_withdrawn_ref text := NULL;
  v_expired_ref text := NULL;
  v_purpose_consent_count integer := 0;
  v_prohibited_ref text := NULL;
  v_duration_consent_count integer := 0;
  v_min_cap_days integer := NULL;
  v_earliest_consent_expiry date := NULL;
  v_any_consent_requires_ethics boolean := false;
  v_requires_ethics boolean := false;

  v_decision text;
  v_reason text;
  v_first_failure_detail text;
  v_eval_id uuid;
  v_eval_time timestamptz := pg_catalog.now();
  v_audit_action text;
  v_is_staff boolean := false;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF p_context NOT IN ('pre_check', 'review_check', 'approval_gate', 'access_check') THEN
    RAISE EXCEPTION 'Invalid evaluation context: %', p_context
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT *
    INTO v_actor
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Active user account required to run policy evaluations.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  v_is_staff := v_actor.role IN ('org_admin', 'governance_reviewer');

  SELECT *
    INTO v_req
    FROM public.access_requests ar
   WHERE ar.id = p_request_id
     AND ar.organisation_id = v_actor.organisation_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Access request not found in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  -- Authorization check: governance staff may evaluate any org request;
  -- requesters may only evaluate their own request in pre_check or access_check context.
  IF NOT v_is_staff THEN
    IF v_req.requester_id <> v_actor.id THEN
      RAISE EXCEPTION 'You are not authorised to evaluate another researcher''s request.'
        USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF p_context NOT IN ('pre_check', 'access_check') THEN
      RAISE EXCEPTION 'Researchers may only invoke pre_check or access_check evaluations.'
        USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;

  SELECT * INTO v_requester FROM public.profiles p WHERE p.id = v_req.requester_id;
  SELECT * INTO v_dataset FROM public.datasets d WHERE d.id = v_req.dataset_id;

  -- --------------------------------------------------------------------------
  -- C1_ROLE_ELIGIBLE: Requester role & account status
  -- --------------------------------------------------------------------------
  IF v_requester.id IS NOT NULL
     AND v_requester.account_status = 'active'
     AND v_requester.role = 'researcher' THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C1_ROLE_ELIGIBLE',
      'name', 'Requester Role & Account',
      'detail', format('Active researcher account verified (%s).', v_requester.email)
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C1_ROLE_ELIGIBLE',
      'name', 'Requester Role & Account',
      'detail', 'Requester account is inactive or lacks an eligible researcher role.',
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C2_ORG_BOUNDARY: Organisation alignment across requester, request & dataset
  -- --------------------------------------------------------------------------
  IF v_requester.organisation_id = v_req.organisation_id
     AND v_dataset.organisation_id = v_req.organisation_id THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C2_ORG_BOUNDARY',
      'name', 'Organisation Boundary',
      'detail', 'Requester, access request, and dataset belong to the same organisation.'
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C2_ORG_BOUNDARY',
      'name', 'Organisation Boundary',
      'detail', 'Request crosses an organisation boundary without a federation policy.',
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C3_DATASET_ACTIVE: Dataset lifecycle availability
  -- --------------------------------------------------------------------------
  IF v_dataset.status = 'active' THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C3_DATASET_ACTIVE',
      'name', 'Dataset Availability',
      'detail', format('Dataset "%s" is active and open for governed access.', v_dataset.name)
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C3_DATASET_ACTIVE',
      'name', 'Dataset Availability',
      'detail', format('Dataset "%s" is currently "%s" and unavailable for access.', v_dataset.name, v_dataset.status),
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C4_PURPOSE_ALLOWED: Dataset permitted research purposes
  -- --------------------------------------------------------------------------
  IF v_req.intended_purpose = ANY(v_dataset.permitted_purposes) THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C4_PURPOSE_ALLOWED',
      'name', 'Dataset Purpose Alignment',
      'detail', format('Intended purpose "%s" is permitted by dataset "%s".', v_req.intended_purpose, v_dataset.name)
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C4_PURPOSE_ALLOWED',
      'name', 'Dataset Purpose Alignment',
      'detail', format('Intended purpose "%s" is not permitted by dataset "%s".', v_req.intended_purpose, v_dataset.name),
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C5_CONSENT_ACTIVE: Live, active, un-withdrawn, non-expired consent exists
  -- --------------------------------------------------------------------------
  SELECT count(*)::integer
    INTO v_active_consent_count
    FROM public.consent_records cr
   WHERE cr.dataset_id = v_dataset.id
     AND cr.organisation_id = v_dataset.organisation_id
     AND cr.status = 'active'
     AND cr.withdrawal_status = 'not_withdrawn'
     AND cr.effective_date <= CURRENT_DATE
     AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE);

  IF v_active_consent_count > 0 THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C5_CONSENT_ACTIVE',
      'name', 'Live Un-Withdrawn Consent',
      'detail', format('%s active, un-withdrawn consent record(s) found for this dataset.', v_active_consent_count)
    ));
  ELSE
    SELECT cr.consent_reference
      INTO v_withdrawn_ref
      FROM public.consent_records cr
     WHERE cr.dataset_id = v_dataset.id
       AND cr.organisation_id = v_dataset.organisation_id
       AND cr.withdrawal_status <> 'not_withdrawn'
     ORDER BY cr.withdrawn_at DESC NULLS LAST, cr.updated_at DESC
     LIMIT 1;

    SELECT cr.consent_reference
      INTO v_expired_ref
      FROM public.consent_records cr
     WHERE cr.dataset_id = v_dataset.id
       AND cr.organisation_id = v_dataset.organisation_id
       AND (cr.status = 'expired' OR (cr.expiry_date IS NOT NULL AND cr.expiry_date < CURRENT_DATE))
     ORDER BY cr.expiry_date DESC NULLS LAST
     LIMIT 1;

    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C5_CONSENT_ACTIVE',
      'name', 'Live Un-Withdrawn Consent',
      'detail', CASE
        WHEN v_withdrawn_ref IS NOT NULL THEN
          format('No active consent available: consent record %s was withdrawn.', v_withdrawn_ref)
        WHEN v_expired_ref IS NOT NULL THEN
          format('No active consent available: consent record %s has expired.', v_expired_ref)
        ELSE
          'No active, un-withdrawn consent record exists for this dataset.'
      END,
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C6_CONSENT_PURPOSE: Active consent permits intended_purpose & does not prohibit it
  -- --------------------------------------------------------------------------
  SELECT count(*)::integer
    INTO v_purpose_consent_count
    FROM public.consent_records cr
   WHERE cr.dataset_id = v_dataset.id
     AND cr.organisation_id = v_dataset.organisation_id
     AND cr.status = 'active'
     AND cr.withdrawal_status = 'not_withdrawn'
     AND cr.effective_date <= CURRENT_DATE
     AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE)
     AND v_req.intended_purpose = ANY(cr.permitted_purposes)
     AND NOT (v_req.intended_purpose = ANY(cr.prohibited_purposes));

  IF v_purpose_consent_count > 0 THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C6_CONSENT_PURPOSE',
      'name', 'Consent Purpose Compatibility',
      'detail', format('%s active consent record(s) explicitly permit purpose "%s".', v_purpose_consent_count, v_req.intended_purpose)
    ));
  ELSE
    SELECT cr.consent_reference
      INTO v_prohibited_ref
      FROM public.consent_records cr
     WHERE cr.dataset_id = v_dataset.id
       AND cr.organisation_id = v_dataset.organisation_id
       AND cr.status = 'active'
       AND cr.withdrawal_status = 'not_withdrawn'
       AND v_req.intended_purpose = ANY(cr.prohibited_purposes)
     LIMIT 1;

    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C6_CONSENT_PURPOSE',
      'name', 'Consent Purpose Compatibility',
      'detail', CASE
        WHEN v_prohibited_ref IS NOT NULL THEN
          format('Active consent %s explicitly prohibits purpose "%s".', v_prohibited_ref, v_req.intended_purpose)
        ELSE
          format('Active consent records do not permit intended purpose "%s".', v_req.intended_purpose)
      END,
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C7_DURATION_LIMIT: Requested duration within consent cap & expiry window
  -- --------------------------------------------------------------------------
  SELECT
    count(*)::integer,
    max(cr.max_duration_days),
    max(cr.expiry_date)
    INTO v_duration_consent_count, v_min_cap_days, v_earliest_consent_expiry
    FROM public.consent_records cr
   WHERE cr.dataset_id = v_dataset.id
     AND cr.organisation_id = v_dataset.organisation_id
     AND cr.status = 'active'
     AND cr.withdrawal_status = 'not_withdrawn'
     AND cr.effective_date <= CURRENT_DATE
     AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE)
     AND v_req.intended_purpose = ANY(cr.permitted_purposes)
     AND NOT (v_req.intended_purpose = ANY(cr.prohibited_purposes))
     AND (cr.max_duration_days IS NULL OR v_req.duration_days <= cr.max_duration_days)
     AND (cr.expiry_date IS NULL OR (CURRENT_DATE + v_req.duration_days) <= cr.expiry_date);

  IF v_duration_consent_count > 0 THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C7_DURATION_LIMIT',
      'name', 'Consent Duration & Expiry',
      'detail', format('Requested duration (%s days) complies with matching consent duration and expiry limits.', v_req.duration_days)
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C7_DURATION_LIMIT',
      'name', 'Consent Duration & Expiry',
      'detail', format('Requested duration (%s days) exceeds applicable consent duration limit or consent expiry window.', v_req.duration_days),
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C8_SENSITIVITY_GUARD: Ethics reference required for high/restricted or ethics-gated consent
  -- --------------------------------------------------------------------------
  SELECT coalesce(bool_or(cr.requires_ethics_approval), false)
    INTO v_any_consent_requires_ethics
    FROM public.consent_records cr
   WHERE cr.dataset_id = v_dataset.id
     AND cr.organisation_id = v_dataset.organisation_id
     AND cr.status = 'active'
     AND cr.withdrawal_status = 'not_withdrawn'
     AND cr.effective_date <= CURRENT_DATE
     AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE)
     AND v_req.intended_purpose = ANY(cr.permitted_purposes)
     AND NOT (v_req.intended_purpose = ANY(cr.prohibited_purposes));

  v_requires_ethics := (v_dataset.sensitivity_level IN ('high', 'restricted')) OR v_any_consent_requires_ethics;

  IF NOT v_requires_ethics THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C8_SENSITIVITY_GUARD',
      'name', 'Sensitivity & Ethics Safeguards',
      'detail', format('Dataset sensitivity (%s) does not mandate an ethics approval reference.', v_dataset.sensitivity_level)
    ));
  ELSIF char_length(btrim(coalesce(v_req.ethics_approval_ref, ''))) >= 3 THEN
    v_passed := v_passed || jsonb_build_array(jsonb_build_object(
      'code', 'C8_SENSITIVITY_GUARD',
      'name', 'Sensitivity & Ethics Safeguards',
      'detail', format('Ethics approval reference "%s" supplied for %s sensitivity / ethics-gated consent.', btrim(v_req.ethics_approval_ref), v_dataset.sensitivity_level)
    ));
  ELSE
    v_failed := v_failed || jsonb_build_array(jsonb_build_object(
      'code', 'C8_SENSITIVITY_GUARD',
      'name', 'Sensitivity & Ethics Safeguards',
      'detail', format('Dataset sensitivity (%s) or consent policy requires a valid ethics approval reference.', v_dataset.sensitivity_level),
      'severity', 'blocking'
    ));
  END IF;

  -- --------------------------------------------------------------------------
  -- C9_GOVERNANCE_APPROVAL: Active, non-expired approval (access_check only)
  -- --------------------------------------------------------------------------
  IF p_context = 'access_check' THEN
    IF v_req.status = 'approved'
       AND (v_req.approved_expires_at IS NULL OR v_req.approved_expires_at > v_eval_time) THEN
      v_passed := v_passed || jsonb_build_array(jsonb_build_object(
        'code', 'C9_GOVERNANCE_APPROVAL',
        'name', 'Active Governance Approval',
        'detail', CASE
          WHEN v_req.approved_expires_at IS NOT NULL THEN
            format('Governance approval is active until %s.', to_char(v_req.approved_expires_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI UTC'))
          ELSE
            'Governance approval is currently active.'
        END
      ));
    ELSE
      v_failed := v_failed || jsonb_build_array(jsonb_build_object(
        'code', 'C9_GOVERNANCE_APPROVAL',
        'name', 'Active Governance Approval',
        'detail', CASE
          WHEN v_req.status = 'approved' AND v_req.approved_expires_at <= v_eval_time THEN
            format('Governance approval expired on %s.', to_char(v_req.approved_expires_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI UTC'))
          ELSE
            format('Request does not hold an active governance approval (current status: "%s").', v_req.status)
        END,
        'severity', 'blocking'
      ));
    END IF;
  END IF;

  -- --------------------------------------------------------------------------
  -- Final Decision & Immutable Persistence
  -- --------------------------------------------------------------------------
  IF jsonb_array_length(v_failed) = 0 THEN
    v_decision := 'ALLOW';
    v_reason := CASE
      WHEN p_context = 'access_check' THEN
        format('Access allowed under %s: all %s consent, purpose, sensitivity, and approval conditions passed.', v_policy_version, jsonb_array_length(v_passed))
      ELSE
        format('Policy eligible under %s: all %s pre-approval conditions passed.', v_policy_version, jsonb_array_length(v_passed))
    END;
  ELSE
    v_decision := 'DENY';
    v_first_failure_detail := v_failed -> 0 ->> 'detail';
    v_reason := format(
      'Denied under %s (%s failed condition(s)): %s',
      v_policy_version,
      jsonb_array_length(v_failed),
      v_first_failure_detail
    );
  END IF;

  INSERT INTO public.policy_evaluations (
    organisation_id,
    request_id,
    policy_version,
    evaluation_context,
    decision,
    reason,
    passed_conditions,
    failed_conditions,
    evaluated_by,
    evaluated_at
  )
  VALUES (
    v_req.organisation_id,
    v_req.id,
    v_policy_version,
    p_context,
    v_decision,
    v_reason,
    v_passed,
    v_failed,
    v_actor.id,
    v_eval_time
  )
  RETURNING id INTO v_eval_id;

  v_audit_action := CASE
    WHEN p_context = 'access_check' AND v_decision = 'ALLOW' THEN 'access.allowed'
    WHEN p_context = 'access_check' AND v_decision = 'DENY' THEN 'access.denied'
    ELSE 'policy.evaluated'
  END;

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
    v_req.organisation_id,
    v_actor.id,
    v_actor.role,
    v_audit_action,
    'policy_evaluation',
    v_eval_id,
    format('[%s] %s (%s) on request "%s": %s', v_decision, v_policy_version, p_context, v_req.project_title, v_reason),
    jsonb_build_object(
      'request_id', v_req.id,
      'dataset_id', v_dataset.id,
      'dataset_name', v_dataset.name,
      'policy_version', v_policy_version,
      'evaluation_context', p_context,
      'decision', v_decision,
      'passed_count', jsonb_array_length(v_passed),
      'failed_count', jsonb_array_length(v_failed),
      'failed_codes', (
        SELECT coalesce(jsonb_agg(elem ->> 'code'), '[]'::jsonb)
          FROM jsonb_array_elements(v_failed) AS elem
      )
    )
  );

  RETURN jsonb_build_object(
    'evaluation_id', v_eval_id,
    'policy_version', v_policy_version,
    'context', p_context,
    'decision', v_decision,
    'reason', v_reason,
    'passed_conditions', v_passed,
    'failed_conditions', v_failed,
    'evaluated_at', v_eval_time
  );
END;
$$;

REVOKE ALL ON FUNCTION public.evaluate_access_policy(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.evaluate_access_policy(uuid, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- Upgrade submit_access_request so every newly submitted request automatically
-- records an initial cpbac-v1.0.0 pre_check evaluation snapshot.
-- ----------------------------------------------------------------------------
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

  -- Record automatic cpbac-v1.0.0 pre-check snapshot for requester & reviewers
  PERFORM public.evaluate_access_policy(v_created.id, 'pre_check');

  RETURN v_created;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_access_request(uuid, text, text, text, text, text, integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_access_request(uuid, text, text, text, text, text, integer, text) TO authenticated;

-- ============================================================================
-- HealthCommons Migration 0008: Governance Review & Policy-Gated Approval RPCs
-- Functions:
--   - public.start_request_review(p_request_id)
--   - public.record_review_recommendation(p_request_id, p_decision_type, p_rationale)
--   - public.finalize_access_request(p_request_id, p_action, p_rationale)
--
-- IMPORTANT: When finalizing an approval, if cpbac-v1.0.0 approval_gate returns
-- DENY, the RPC leaves access_requests.status unchanged AND commits the failed
-- policy_evaluations + audit_logs snapshot (returning applied = false) rather
-- than rolling back the audit trail.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. start_request_review: Transitions pending -> under_review + review_check
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.start_request_review(
  p_request_id uuid
)
RETURNS public.access_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor public.profiles;
  v_req public.access_requests;
  v_updated public.access_requests;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_actor
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active'
     AND p.role IN ('org_admin', 'governance_reviewer');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Governance reviewer or administrator role required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_req
    FROM public.access_requests ar
   WHERE ar.id = p_request_id
     AND ar.organisation_id = v_actor.organisation_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Access request not found in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  IF v_req.status = 'pending' THEN
    UPDATE public.access_requests
       SET status = 'under_review'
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
      v_actor.organisation_id,
      v_actor.id,
      v_actor.role,
      'request.under_review',
      'access_request',
      v_updated.id,
      format('Moved request "%s" into governance review.', v_updated.project_title),
      jsonb_build_object(
        'previous_status', v_req.status,
        'new_status', v_updated.status
      )
    );
  ELSE
    v_updated := v_req;
  END IF;

  PERFORM public.evaluate_access_policy(v_updated.id, 'review_check');

  RETURN v_updated;
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. record_review_recommendation: Reviewer recommendation linked to policy run
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.record_review_recommendation(
  p_request_id uuid,
  p_decision_type text,
  p_rationale text
)
RETURNS public.review_decisions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor public.profiles;
  v_req public.access_requests;
  v_eval jsonb;
  v_eval_id uuid;
  v_decision public.review_decisions;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_actor
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active'
     AND p.role IN ('org_admin', 'governance_reviewer');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active governance reviewers or administrators may record recommendations.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF p_decision_type NOT IN ('recommend_approve', 'recommend_reject', 'request_changes') THEN
    RAISE EXCEPTION 'Invalid recommendation type: %', p_decision_type
      USING ERRCODE = 'check_violation';
  END IF;

  IF char_length(btrim(coalesce(p_rationale, ''))) < 10 THEN
    RAISE EXCEPTION 'Recommendation rationale must be at least 10 characters.'
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT *
    INTO v_req
    FROM public.access_requests ar
   WHERE ar.id = p_request_id
     AND ar.organisation_id = v_actor.organisation_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Access request not found in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  IF v_req.status NOT IN ('pending', 'under_review') THEN
    RAISE EXCEPTION 'Recommendations can only be added to pending or under-review requests (current status: %).', v_req.status
      USING ERRCODE = 'check_violation';
  END IF;

  -- Run live review_check policy evaluation to anchor the recommendation
  v_eval := public.evaluate_access_policy(v_req.id, 'review_check');
  v_eval_id := (v_eval ->> 'evaluation_id')::uuid;

  IF v_req.status = 'pending' THEN
    UPDATE public.access_requests
       SET status = 'under_review'
     WHERE id = v_req.id;
  END IF;

  INSERT INTO public.review_decisions (
    organisation_id,
    request_id,
    reviewer_id,
    decision_type,
    rationale,
    policy_evaluation_id
  )
  VALUES (
    v_actor.organisation_id,
    v_req.id,
    v_actor.id,
    p_decision_type,
    btrim(p_rationale),
    v_eval_id
  )
  RETURNING * INTO v_decision;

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
    'review.recommended',
    'review_decision',
    v_decision.id,
    format('Recorded %s recommendation on request "%s".', p_decision_type, v_req.project_title),
    jsonb_build_object(
      'request_id', v_req.id,
      'decision_type', p_decision_type,
      'policy_evaluation_id', v_eval_id,
      'policy_decision', v_eval ->> 'decision',
      'rationale', btrim(p_rationale)
    )
  );

  RETURN v_decision;
END;
$$;

-- ----------------------------------------------------------------------------
-- 3. finalize_access_request: Policy-gated approve, reject, or revoke
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.finalize_access_request(
  p_request_id uuid,
  p_action text,
  p_rationale text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor public.profiles;
  v_req public.access_requests;
  v_updated public.access_requests;
  v_eval jsonb;
  v_eval_id uuid;
  v_decision_row public.review_decisions;
  v_max_consent_expiry date;
  v_requested_expires_at timestamptz;
  v_consent_expires_at timestamptz;
  v_final_expires_at timestamptz := NULL;
  v_audit_action text;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT *
    INTO v_actor
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Active user account required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF NOT (
    v_actor.role = 'org_admin'
    OR (v_actor.role = 'governance_reviewer' AND v_actor.can_final_approve = true)
  ) THEN
    RAISE EXCEPTION 'Final approval, rejection, or revocation requires Organisation Admin role or delegated reviewer approval authority.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF p_action NOT IN ('approved', 'rejected', 'revoked') THEN
    RAISE EXCEPTION 'Invalid final action: %', p_action
      USING ERRCODE = 'check_violation';
  END IF;

  IF char_length(btrim(coalesce(p_rationale, ''))) < 10 THEN
    RAISE EXCEPTION 'A written decision reason of at least 10 characters is required.'
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT *
    INTO v_req
    FROM public.access_requests ar
   WHERE ar.id = p_request_id
     AND ar.organisation_id = v_actor.organisation_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Access request not found in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  IF p_action IN ('approved', 'rejected') AND v_req.status NOT IN ('pending', 'under_review') THEN
    RAISE EXCEPTION 'Only pending or under-review requests can be % (current status: %).', p_action, v_req.status
      USING ERRCODE = 'check_violation';
  END IF;

  IF p_action = 'revoked' AND v_req.status <> 'approved' THEN
    RAISE EXCEPTION 'Only currently approved requests can be revoked (current status: %).', v_req.status
      USING ERRCODE = 'check_violation';
  END IF;

  -- Policy Gate Enforcement for Approvals
  IF p_action = 'approved' THEN
    v_eval := public.evaluate_access_policy(v_req.id, 'approval_gate');
    v_eval_id := (v_eval ->> 'evaluation_id')::uuid;

    IF (v_eval ->> 'decision') <> 'ALLOW' THEN
      -- Preserve the persisted DENY evaluation and audit log without modifying request status
      RETURN jsonb_build_object(
        'applied', false,
        'blocked_by_policy', true,
        'message', coalesce(v_eval ->> 'reason', 'Approval blocked by CPBAC policy gate.'),
        'request', to_jsonb(v_req),
        'evaluation', v_eval
      );
    END IF;

    -- Compute approval expiry capped by matching consent expiry date when applicable
    v_requested_expires_at := pg_catalog.now() + make_interval(days => v_req.duration_days);

    SELECT max(cr.expiry_date)
      INTO v_max_consent_expiry
      FROM public.consent_records cr
     WHERE cr.dataset_id = v_req.dataset_id
       AND cr.organisation_id = v_req.organisation_id
       AND cr.status = 'active'
       AND cr.withdrawal_status = 'not_withdrawn'
       AND cr.effective_date <= CURRENT_DATE
       AND (cr.expiry_date IS NULL OR cr.expiry_date >= CURRENT_DATE)
       AND v_req.intended_purpose = ANY(cr.permitted_purposes)
       AND NOT (v_req.intended_purpose = ANY(cr.prohibited_purposes))
       AND cr.expiry_date IS NOT NULL;

    -- Only cap if NO uncapped matching consent exists
    IF v_max_consent_expiry IS NOT NULL AND NOT EXISTS (
      SELECT 1
        FROM public.consent_records cr
       WHERE cr.dataset_id = v_req.dataset_id
         AND cr.organisation_id = v_req.organisation_id
         AND cr.status = 'active'
         AND cr.withdrawal_status = 'not_withdrawn'
         AND cr.effective_date <= CURRENT_DATE
         AND cr.expiry_date IS NULL
         AND v_req.intended_purpose = ANY(cr.permitted_purposes)
         AND NOT (v_req.intended_purpose = ANY(cr.prohibited_purposes))
    ) THEN
      v_consent_expires_at := ((v_max_consent_expiry::timestamp + interval '23 hours 59 minutes 59 seconds') AT TIME ZONE 'UTC');
      v_final_expires_at := LEAST(v_requested_expires_at, v_consent_expires_at);
    ELSE
      v_final_expires_at := v_requested_expires_at;
    END IF;
  ELSE
    v_eval := public.evaluate_access_policy(v_req.id, 'review_check');
    v_eval_id := (v_eval ->> 'evaluation_id')::uuid;
    v_final_expires_at := CASE WHEN p_action = 'revoked' THEN pg_catalog.now() ELSE NULL END;
  END IF;

  UPDATE public.access_requests
     SET status = p_action,
         decision_summary = btrim(p_rationale),
         decided_by = v_actor.id,
         decided_at = pg_catalog.now(),
         approved_expires_at = CASE
           WHEN p_action = 'approved' THEN v_final_expires_at
           WHEN p_action = 'revoked' THEN pg_catalog.now()
           ELSE NULL
         END
   WHERE id = v_req.id
  RETURNING * INTO v_updated;

  INSERT INTO public.review_decisions (
    organisation_id,
    request_id,
    reviewer_id,
    decision_type,
    rationale,
    policy_evaluation_id
  )
  VALUES (
    v_actor.organisation_id,
    v_updated.id,
    v_actor.id,
    p_action,
    btrim(p_rationale),
    v_eval_id
  )
  RETURNING * INTO v_decision_row;

  v_audit_action := 'request.' || p_action;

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
    v_audit_action,
    'access_request',
    v_updated.id,
    format('Marked request "%s" as %s.', v_updated.project_title, p_action),
    jsonb_build_object(
      'previous_status', v_req.status,
      'new_status', v_updated.status,
      'decision_id', v_decision_row.id,
      'policy_evaluation_id', v_eval_id,
      'policy_decision', v_eval ->> 'decision',
      'approved_expires_at', v_updated.approved_expires_at,
      'rationale', btrim(p_rationale)
    )
  );

  RETURN jsonb_build_object(
    'applied', true,
    'blocked_by_policy', false,
    'message', format('Request successfully marked as %s.', p_action),
    'request', to_jsonb(v_updated),
    'decision', to_jsonb(v_decision_row),
    'evaluation', v_eval
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_request_review(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_request_review(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.record_review_recommendation(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_review_recommendation(uuid, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.finalize_access_request(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_access_request(uuid, text, text) TO authenticated;

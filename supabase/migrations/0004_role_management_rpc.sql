-- ============================================================================
-- HealthCommons Migration 0004: Role & Governance Authority Management RPC
-- Allows org_admin users to safely assign governance_reviewer / org_admin /
-- researcher roles and toggle can_final_approve with server-side checks and
-- automatic immutable audit logging.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.update_member_governance_role(
  p_target_user_id uuid,
  p_new_role text,
  p_can_final_approve boolean DEFAULT false
)
RETURNS public.profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_org_id uuid;
  v_actor_role text;
  v_target public.profiles;
  v_updated public.profiles;
  v_effective_approve boolean;
  v_remaining_admins integer;
  v_action text;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  SELECT p.organisation_id, p.role
    INTO v_actor_org_id, v_actor_role
    FROM public.profiles p
   WHERE p.id = v_actor_id
     AND p.account_status = 'active';

  IF v_actor_role IS DISTINCT FROM 'org_admin' THEN
    RAISE EXCEPTION 'Only an active organisation administrator can modify user roles.'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF p_new_role NOT IN ('org_admin', 'governance_reviewer', 'researcher') THEN
    RAISE EXCEPTION 'Invalid role specified: %', p_new_role
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT *
    INTO v_target
    FROM public.profiles p
   WHERE p.id = p_target_user_id
     AND p.organisation_id = v_actor_org_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Target user not found in your organisation.'
      USING ERRCODE = 'no_data_found';
  END IF;

  -- Prevent demoting the last remaining active org_admin in the organisation
  IF v_target.role = 'org_admin' AND p_new_role <> 'org_admin' THEN
    SELECT count(*)
      INTO v_remaining_admins
      FROM public.profiles p
     WHERE p.organisation_id = v_actor_org_id
       AND p.role = 'org_admin'
       AND p.account_status = 'active'
       AND p.id <> v_target.id;

    IF v_remaining_admins < 1 THEN
      RAISE EXCEPTION 'Cannot remove the last active organisation administrator.'
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  -- Normalize approval authority by role
  IF p_new_role = 'org_admin' THEN
    v_effective_approve := true;
  ELSIF p_new_role = 'governance_reviewer' THEN
    v_effective_approve := coalesce(p_can_final_approve, false);
  ELSE
    v_effective_approve := false;
  END IF;

  -- Authorize privileged column update for this transaction only
  PERFORM pg_catalog.set_config(
    'healthcommons.allow_privileged_profile_update',
    'true',
    true
  );

  UPDATE public.profiles
     SET role = p_new_role,
         can_final_approve = v_effective_approve
   WHERE id = v_target.id
  RETURNING * INTO v_updated;

  -- Record immutable audit log if role or authority changed
  IF v_target.role IS DISTINCT FROM v_updated.role
     OR v_target.can_final_approve IS DISTINCT FROM v_updated.can_final_approve THEN
    v_action := CASE
      WHEN v_target.role IS DISTINCT FROM v_updated.role THEN 'permission.role_changed'
      ELSE 'permission.authority_changed'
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
      v_actor_org_id,
      v_actor_id,
      v_actor_role,
      v_action,
      'profile',
      v_updated.id,
      format(
        'Updated %s role from %s to %s (final approval authority: %s).',
        v_updated.email,
        v_target.role,
        v_updated.role,
        CASE WHEN v_updated.can_final_approve THEN 'enabled' ELSE 'disabled' END
      ),
      jsonb_build_object(
        'target_email', v_updated.email,
        'previous_role', v_target.role,
        'new_role', v_updated.role,
        'previous_can_final_approve', v_target.can_final_approve,
        'new_can_final_approve', v_updated.can_final_approve
      )
    );
  END IF;

  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.update_member_governance_role(uuid, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_member_governance_role(uuid, text, boolean) TO authenticated;

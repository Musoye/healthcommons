-- ============================================================================
-- HealthCommons Migration 0009: Dataset & Consent Automatic Audit Triggers
-- Automatically appends immutable audit_logs entries on every INSERT or UPDATE
-- to public.datasets and public.consent_records.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Dataset audit trigger (dataset.created, dataset.updated, dataset.status_changed)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.audit_dataset_changes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := coalesce((SELECT auth.uid()), NEW.updated_by, NEW.created_by);
  v_actor_role text := 'system';
  v_action text;
  v_summary text;
  v_changed_fields text[] := '{}'::text[];
BEGIN
  IF v_actor_id IS NOT NULL THEN
    SELECT p.role
      INTO v_actor_role
      FROM public.profiles p
     WHERE p.id = v_actor_id;
    v_actor_role := coalesce(v_actor_role, 'system');
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_action := 'dataset.created';
    v_summary := format('Registered dataset "%s" (sensitivity: %s, status: %s).', NEW.name, NEW.sensitivity_level, NEW.status);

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
      NEW.organisation_id,
      v_actor_id,
      v_actor_role,
      v_action,
      'dataset',
      NEW.id,
      v_summary,
      jsonb_build_object(
        'name', NEW.name,
        'health_domain_id', NEW.health_domain_id,
        'sensitivity_level', NEW.sensitivity_level,
        'data_owner', NEW.data_owner,
        'permitted_purposes', NEW.permitted_purposes,
        'status', NEW.status
      )
    );
    RETURN NEW;
  END IF;

  -- TG_OP = 'UPDATE'
  IF NEW.name IS DISTINCT FROM OLD.name THEN v_changed_fields := array_append(v_changed_fields, 'name'); END IF;
  IF NEW.description IS DISTINCT FROM OLD.description THEN v_changed_fields := array_append(v_changed_fields, 'description'); END IF;
  IF NEW.health_domain_id IS DISTINCT FROM OLD.health_domain_id THEN v_changed_fields := array_append(v_changed_fields, 'health_domain_id'); END IF;
  IF NEW.sensitivity_level IS DISTINCT FROM OLD.sensitivity_level THEN v_changed_fields := array_append(v_changed_fields, 'sensitivity_level'); END IF;
  IF NEW.data_owner IS DISTINCT FROM OLD.data_owner THEN v_changed_fields := array_append(v_changed_fields, 'data_owner'); END IF;
  IF NEW.permitted_purposes IS DISTINCT FROM OLD.permitted_purposes THEN v_changed_fields := array_append(v_changed_fields, 'permitted_purposes'); END IF;
  IF NEW.consent_requirements IS DISTINCT FROM OLD.consent_requirements THEN v_changed_fields := array_append(v_changed_fields, 'consent_requirements'); END IF;
  IF NEW.status IS DISTINCT FROM OLD.status THEN v_changed_fields := array_append(v_changed_fields, 'status'); END IF;

  IF cardinality(v_changed_fields) = 0 THEN
    RETURN NEW;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    v_action := 'dataset.status_changed';
    v_summary := format('Changed dataset "%s" status from %s to %s.', NEW.name, OLD.status, NEW.status);
  ELSE
    v_action := 'dataset.updated';
    v_summary := format('Updated dataset "%s" metadata (%s).', NEW.name, array_to_string(v_changed_fields, ', '));
  END IF;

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
    NEW.organisation_id,
    v_actor_id,
    v_actor_role,
    v_action,
    'dataset',
    NEW.id,
    v_summary,
    jsonb_build_object(
      'name', NEW.name,
      'previous_status', OLD.status,
      'new_status', NEW.status,
      'previous_sensitivity', OLD.sensitivity_level,
      'new_sensitivity', NEW.sensitivity_level,
      'permitted_purposes', NEW.permitted_purposes,
      'changed_fields', v_changed_fields
    )
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_datasets ON public.datasets;
CREATE TRIGGER trg_audit_datasets
  AFTER INSERT OR UPDATE ON public.datasets
  FOR EACH ROW
  EXECUTE FUNCTION public.audit_dataset_changes();

-- ----------------------------------------------------------------------------
-- 2. Consent record audit trigger (consent.created, consent.updated,
--    consent.status_changed, consent.withdrawn)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.audit_consent_record_changes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := coalesce((SELECT auth.uid()), NEW.updated_by, NEW.created_by);
  v_actor_role text := 'system';
  v_action text;
  v_summary text;
  v_changed_fields text[] := '{}'::text[];
BEGIN
  IF v_actor_id IS NOT NULL THEN
    SELECT p.role
      INTO v_actor_role
      FROM public.profiles p
     WHERE p.id = v_actor_id;
    v_actor_role := coalesce(v_actor_role, 'system');
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_action := 'consent.created';
    v_summary := format('Recorded synthetic consent %s (status: %s).', NEW.consent_reference, NEW.status);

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
      NEW.organisation_id,
      v_actor_id,
      v_actor_role,
      v_action,
      'consent_record',
      NEW.id,
      v_summary,
      jsonb_build_object(
        'consent_reference', NEW.consent_reference,
        'dataset_id', NEW.dataset_id,
        'permitted_purposes', NEW.permitted_purposes,
        'prohibited_purposes', NEW.prohibited_purposes,
        'max_duration_days', NEW.max_duration_days,
        'requires_ethics_approval', NEW.requires_ethics_approval,
        'effective_date', NEW.effective_date,
        'expiry_date', NEW.expiry_date,
        'status', NEW.status,
        'withdrawal_status', NEW.withdrawal_status
      )
    );
    RETURN NEW;
  END IF;

  -- TG_OP = 'UPDATE'
  IF NEW.consent_reference IS DISTINCT FROM OLD.consent_reference THEN v_changed_fields := array_append(v_changed_fields, 'consent_reference'); END IF;
  IF NEW.dataset_id IS DISTINCT FROM OLD.dataset_id THEN v_changed_fields := array_append(v_changed_fields, 'dataset_id'); END IF;
  IF NEW.permitted_purposes IS DISTINCT FROM OLD.permitted_purposes THEN v_changed_fields := array_append(v_changed_fields, 'permitted_purposes'); END IF;
  IF NEW.prohibited_purposes IS DISTINCT FROM OLD.prohibited_purposes THEN v_changed_fields := array_append(v_changed_fields, 'prohibited_purposes'); END IF;
  IF NEW.restrictions_summary IS DISTINCT FROM OLD.restrictions_summary THEN v_changed_fields := array_append(v_changed_fields, 'restrictions_summary'); END IF;
  IF NEW.max_duration_days IS DISTINCT FROM OLD.max_duration_days THEN v_changed_fields := array_append(v_changed_fields, 'max_duration_days'); END IF;
  IF NEW.requires_ethics_approval IS DISTINCT FROM OLD.requires_ethics_approval THEN v_changed_fields := array_append(v_changed_fields, 'requires_ethics_approval'); END IF;
  IF NEW.effective_date IS DISTINCT FROM OLD.effective_date THEN v_changed_fields := array_append(v_changed_fields, 'effective_date'); END IF;
  IF NEW.expiry_date IS DISTINCT FROM OLD.expiry_date THEN v_changed_fields := array_append(v_changed_fields, 'expiry_date'); END IF;
  IF NEW.status IS DISTINCT FROM OLD.status THEN v_changed_fields := array_append(v_changed_fields, 'status'); END IF;
  IF NEW.withdrawal_status IS DISTINCT FROM OLD.withdrawal_status THEN v_changed_fields := array_append(v_changed_fields, 'withdrawal_status'); END IF;
  IF NEW.withdrawal_reason IS DISTINCT FROM OLD.withdrawal_reason THEN v_changed_fields := array_append(v_changed_fields, 'withdrawal_reason'); END IF;

  IF cardinality(v_changed_fields) = 0 THEN
    RETURN NEW;
  END IF;

  IF NEW.withdrawal_status IS DISTINCT FROM OLD.withdrawal_status
     AND NEW.withdrawal_status IN ('withdrawn', 'partially_withdrawn') THEN
    v_action := 'consent.withdrawn';
    v_summary := format(
      'Recorded %s on consent %s: %s',
      replace(NEW.withdrawal_status, '_', ' '),
      NEW.consent_reference,
      coalesce(NEW.withdrawal_reason, 'No reason provided')
    );
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    v_action := 'consent.status_changed';
    v_summary := format('Changed consent %s status from %s to %s.', NEW.consent_reference, OLD.status, NEW.status);
  ELSE
    v_action := 'consent.updated';
    v_summary := format('Updated consent %s (%s).', NEW.consent_reference, array_to_string(v_changed_fields, ', '));
  END IF;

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
    NEW.organisation_id,
    v_actor_id,
    v_actor_role,
    v_action,
    'consent_record',
    NEW.id,
    v_summary,
    jsonb_build_object(
      'consent_reference', NEW.consent_reference,
      'dataset_id', NEW.dataset_id,
      'previous_status', OLD.status,
      'new_status', NEW.status,
      'previous_withdrawal_status', OLD.withdrawal_status,
      'new_withdrawal_status', NEW.withdrawal_status,
      'withdrawal_reason', NEW.withdrawal_reason,
      'withdrawn_at', NEW.withdrawn_at,
      'changed_fields', v_changed_fields
    )
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_consent_records ON public.consent_records;
CREATE TRIGGER trg_audit_consent_records
  AFTER INSERT OR UPDATE ON public.consent_records
  FOR EACH ROW
  EXECUTE FUNCTION public.audit_consent_record_changes();

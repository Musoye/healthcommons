-- ============================================================================
-- HealthCommons End-to-End PostgreSQL Security, RLS & CPBAC Verification Suite
--
-- Run this script in Supabase SQL Editor (or via psql) AFTER applying
-- migrations 0001–0009 and supabase/seed.sql.
--
-- Wrapped in BEGIN ... ROLLBACK so all synthetic test records are cleaned up
-- automatically at the end. Any failed assertion raises an explicit exception.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Test 1: Verify RLS is enabled on all 11 public tables
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_disabled_tables text;
BEGIN
  SELECT string_agg(c.relname, ', ')
    INTO v_disabled_tables
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind = 'r'
     AND c.relname IN (
       'organisations','profiles','health_domains','research_purposes','datasets',
       'consent_records','access_requests','policy_versions','policy_evaluations',
       'review_decisions','audit_logs'
     )
     AND c.relrowsecurity = false;

  IF v_disabled_tables IS NOT NULL THEN
    RAISE EXCEPTION 'TEST 1 FAILED: RLS disabled on tables: %', v_disabled_tables;
  END IF;
  RAISE NOTICE 'PASS [Test 1]: RLS enabled on all 11 public tables.';
END $$;

-- ----------------------------------------------------------------------------
-- Setup 3 synthetic test identities in auth.users (triggers create profiles)
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_admin_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  v_reviewer_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2';
  v_researcher_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3';
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'test-admin@healthcommons.local', 'placeholder', now(), '{"full_name":"Test Org Admin"}'::jsonb, now(), now()),
    (v_reviewer_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'test-reviewer@healthcommons.local', 'placeholder', now(), '{"full_name":"Test Governance Reviewer"}'::jsonb, now(), now()),
    (v_researcher_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'test-researcher@healthcommons.local', 'placeholder', now(), '{"full_name":"Test Researcher"}'::jsonb, now(), now());

  -- Verify trigger defaulted all 3 accounts to least-privilege 'researcher'
  IF EXISTS (
    SELECT 1 FROM public.profiles
     WHERE id IN (v_admin_id, v_reviewer_id, v_researcher_id)
       AND role <> 'researcher'
  ) THEN
    RAISE EXCEPTION 'TEST SETUP FAILED: handle_new_user did not default role to researcher.';
  END IF;

  -- Promote admin & recommendation-only reviewer as DB owner
  UPDATE public.profiles SET role = 'org_admin', can_final_approve = true WHERE id = v_admin_id;
  UPDATE public.profiles SET role = 'governance_reviewer', can_final_approve = false WHERE id = v_reviewer_id;

  RAISE NOTICE 'PASS [Setup]: Synthetic test users provisioned and defaulted to researcher.';
END $$;

-- ----------------------------------------------------------------------------
-- Test 2–4: Researcher privilege isolation (role escalation, draft dataset, consent table)
-- ----------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', true);
SELECT set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3","role":"authenticated"}', true);

DO $$
DECLARE
  v_draft_visible integer;
  v_consent_rows integer;
  v_summary jsonb;
  v_escalation_blocked boolean := false;
BEGIN
  -- Test 2: Researcher cannot self-promote to org_admin
  BEGIN
    UPDATE public.profiles
       SET role = 'org_admin'
     WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3';
  EXCEPTION WHEN insufficient_privilege THEN
    v_escalation_blocked := true;
  END;

  IF NOT v_escalation_blocked THEN
    RAISE EXCEPTION 'TEST 2 FAILED: Researcher was able to modify own role column!';
  END IF;
  RAISE NOTICE 'PASS [Test 2]: Direct researcher role escalation blocked by PostgreSQL.';

  -- Test 3: Draft dataset hidden from researcher
  SELECT count(*) INTO v_draft_visible
    FROM public.datasets
   WHERE id = '33333333-3333-4333-8333-333333333304';

  IF v_draft_visible <> 0 THEN
    RAISE EXCEPTION 'TEST 3 FAILED: Draft dataset was visible to researcher.';
  END IF;
  RAISE NOTICE 'PASS [Test 3]: Draft datasets hidden from researcher via RLS.';

  -- Test 4: Direct consent_records hidden, safe summary RPC succeeds
  SELECT count(*) INTO v_consent_rows FROM public.consent_records;
  IF v_consent_rows <> 0 THEN
    RAISE EXCEPTION 'TEST 4 FAILED: Researcher could read raw consent_records directly.';
  END IF;

  v_summary := public.get_dataset_consent_summary('33333333-3333-4333-8333-333333333301');
  IF coalesce((v_summary ->> 'has_active_consent')::boolean, false) <> true THEN
    RAISE EXCEPTION 'TEST 4 FAILED: Safe consent summary RPC did not detect active consent.';
  END IF;
  RAISE NOTICE 'PASS [Test 4]: Raw consent_records protected; safe summary RPC succeeded.';
END $$;

-- ----------------------------------------------------------------------------
-- Test 5–8: Purpose-mismatch block, reviewer authority, dynamic consent withdrawal & audit immutability
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  v_bad_req public.access_requests;
  v_good_req public.access_requests;
  v_finalize_bad jsonb;
  v_finalize_good jsonb;
  v_access_before jsonb;
  v_access_after jsonb;
  v_reviewer_blocked boolean := false;
  v_audit_update_blocked boolean := false;
  v_audit_delete_blocked boolean := false;
BEGIN
  -- Acting as Researcher: submit 1 purpose-mismatched request & 1 compliant request
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3","role":"authenticated"}', true);

  v_bad_req := public.submit_access_request(
    '33333333-3333-4333-8333-333333333301',
    'Commercial App Prototype Test',
    'Evaluating commercial algorithm viability using maternal outcomes metadata.',
    'commercial_product_dev',
    'Testing that CPBAC rejects commercial reuse against maternal community consent.',
    'Aggregate delivery counts across clinics.',
    90,
    'IRB-2026-999'
  );

  v_good_req := public.submit_access_request(
    '33333333-3333-4333-8333-333333333301',
    'Maternal Antenatal Continuity Audit',
    'Public-interest maternal health evaluation of antenatal follow-up completion.',
    'maternal_health',
    'Directly aligned with maternal health community consent for quality improvement.',
    'Aggregate clinic-level antenatal follow-up completion metrics.',
    90,
    'IRB-2026-042'
  );

  -- Acting as recommendation-only Governance Reviewer (Test 6)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2","role":"authenticated"}', true);

  PERFORM public.record_review_recommendation(
    v_good_req.id,
    'recommend_approve',
    'Purpose matches maternal health consent and IRB reference is valid.'
  );

  BEGIN
    PERFORM public.finalize_access_request(
      v_good_req.id,
      'approved',
      'Attempting unauthorized final approval as recommendation-only reviewer.'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_reviewer_blocked := true;
  END;

  IF NOT v_reviewer_blocked THEN
    RAISE EXCEPTION 'TEST 6 FAILED: Recommendation-only reviewer executed final approval!';
  END IF;
  RAISE NOTICE 'PASS [Test 6]: Recommendation-only reviewer allowed to recommend, blocked from final approval.';

  -- Acting as Org Admin: test purpose-mismatch approval block (Test 5)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1","role":"authenticated"}', true);

  v_finalize_bad := public.finalize_access_request(
    v_bad_req.id,
    'approved',
    'Attempting to approve a purpose-mismatched commercial request.'
  );

  IF (v_finalize_bad ->> 'applied')::boolean <> false
     OR (v_finalize_bad ->> 'blocked_by_policy')::boolean <> true THEN
    RAISE EXCEPTION 'TEST 5 FAILED: Purpose-mismatched request was not blocked by approval_gate!';
  END IF;
  RAISE NOTICE 'PASS [Test 5]: Purpose-mismatched approval blocked by cpbac-v1.0.0 approval_gate (audit preserved).';

  -- Acting as Org Admin: approve compliant request (Test 7a)
  v_finalize_good := public.finalize_access_request(
    v_good_req.id,
    'approved',
    'Compliant maternal health purpose, valid IRB reference, active consent verified.'
  );

  IF (v_finalize_good ->> 'applied')::boolean <> true THEN
    RAISE EXCEPTION 'TEST 7a FAILED: Compliant request approval unexpectedly blocked: %', v_finalize_good;
  END IF;

  -- Acting as Researcher: Simulated Access Check -> ALLOW (Test 7b)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3","role":"authenticated"}', true);
  v_access_before := public.evaluate_access_policy(v_good_req.id, 'access_check');

  IF (v_access_before ->> 'decision') <> 'ALLOW' THEN
    RAISE EXCEPTION 'TEST 7b FAILED: Expected ALLOW before consent withdrawal, got %', v_access_before;
  END IF;

  -- Acting as Org Admin: withdraw linked consent CONSENT-MCH-2026-001 (Test 7c)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1","role":"authenticated"}', true);
  UPDATE public.consent_records
     SET withdrawal_status = 'withdrawn',
         withdrawal_reason = 'Synthetic verification test: community consent withdrawn.'
   WHERE id = '44444444-4444-4444-8444-444444444401';

  -- Acting as Researcher: re-run Simulated Access Check -> immediate DENY (Test 7d)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3","role":"authenticated"}', true);
  v_access_after := public.evaluate_access_policy(v_good_req.id, 'access_check');

  IF (v_access_after ->> 'decision') <> 'DENY'
     OR position('C5_CONSENT_ACTIVE' in (v_access_after ->> 'failed_conditions')) = 0 THEN
    RAISE EXCEPTION 'TEST 7d FAILED: Expected immediate DENY citing C5_CONSENT_ACTIVE after withdrawal, got %', v_access_after;
  END IF;
  RAISE NOTICE 'PASS [Test 7]: Approved request returned ALLOW, then immediately returned DENY (C5_CONSENT_ACTIVE) after consent withdrawal.';

  -- Acting as Org Admin: verify audit_logs immutability (Test 8)
  PERFORM set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1","role":"authenticated"}', true);

  BEGIN
    UPDATE public.audit_logs SET summary = 'tampered' WHERE id IS NOT NULL;
  EXCEPTION WHEN insufficient_privilege THEN
    v_audit_update_blocked := true;
  END;

  BEGIN
    DELETE FROM public.audit_logs WHERE id IS NOT NULL;
  EXCEPTION WHEN insufficient_privilege THEN
    v_audit_delete_blocked := true;
  END;

  IF NOT v_audit_update_blocked OR NOT v_audit_delete_blocked THEN
    RAISE EXCEPTION 'TEST 8 FAILED: audit_logs mutation was not blocked!';
  END IF;
  RAISE NOTICE 'PASS [Test 8]: audit_logs UPDATE and DELETE blocked for authenticated org_admin.';
END $$;

ROLLBACK;

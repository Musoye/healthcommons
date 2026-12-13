-- ============================================================================
-- HealthCommons Synthetic Seed Data (Idempotent)
-- Safe to run after migrations 0001–0003 in either Hosted Supabase SQL Editor
-- or local Supabase CLI (`supabase db reset`).
--
-- IMPORTANT: All datasets and consent records below are 100% SYNTHETIC
-- governance metadata for demonstration and research testing only.
-- ============================================================================

-- 1. Default Synthetic Organisation
INSERT INTO public.organisations (id, name, slug, description, is_default)
VALUES (
  '11111111-1111-4111-8111-111111111111',
  'Metro Community Health Trust',
  'metro-community-health-trust',
  'Synthetic demonstration healthcare organisation stewarding multi-domain community health datasets.',
  true
)
ON CONFLICT (slug) DO NOTHING;

-- 2. Configurable Health Domains (3 initial domains; extensible by org_admin)
INSERT INTO public.health_domains (id, organisation_id, code, name, description, is_active)
VALUES
  (
    '22222222-2222-4222-8222-222222222201',
    '11111111-1111-4111-8111-111111111111',
    'maternal_child_health',
    'Maternal & Child Health',
    'Antenatal, perinatal, postnatal, and early-childhood community care indicators.',
    true
  ),
  (
    '22222222-2222-4222-8222-222222222202',
    '11111111-1111-4111-8111-111111111111',
    'mental_health',
    'Mental Health',
    'Community behavioural health, outpatient counselling, and mental wellbeing outcomes.',
    true
  ),
  (
    '22222222-2222-4222-8222-222222222203',
    '11111111-1111-4111-8111-111111111111',
    'general_community_health',
    'General Community Health',
    'Primary care utilisation, preventive screening, and neighbourhood chronic-disease trends.',
    true
  )
ON CONFLICT (organisation_id, code) DO NOTHING;

-- 3. Controlled Vocabulary of Research Purposes
INSERT INTO public.research_purposes (code, label, description, is_commercial, is_active)
VALUES
  (
    'maternal_health',
    'Maternal & Perinatal Health Research',
    'Public-interest studies improving antenatal, childbirth, and postnatal care outcomes.',
    false,
    true
  ),
  (
    'mental_health_outcomes',
    'Mental Health Outcomes Research',
    'Clinical or community research evaluating mental health interventions and support access.',
    false,
    true
  ),
  (
    'community_epidemiology',
    'Community Epidemiology',
    'Population-level disease prevalence, social determinants, and disparity analysis.',
    false,
    true
  ),
  (
    'service_quality_improvement',
    'Health Service Quality Improvement',
    'Evaluation of clinical workflows, care continuity, and equitable service delivery.',
    false,
    true
  ),
  (
    'public_health_surveillance',
    'Public Health Surveillance',
    'Aggregate monitoring of preventive care uptake, outbreaks, and regional health indicators.',
    false,
    true
  ),
  (
    'longitudinal_cohort_study',
    'Longitudinal Cohort Study',
    'Multi-year observational studies tracking health trajectories under strict ethics oversight.',
    false,
    true
  ),
  (
    'commercial_product_dev',
    'Commercial Product Development',
    'Proprietary product, algorithm, or commercial marketing development (typically excluded by community consent).',
    true,
    true
  )
ON CONFLICT (code) DO NOTHING;

-- 4. Policy Version Registry (cpbac-v1.0.0)
INSERT INTO public.policy_versions (version, name, description, rules_spec, is_active)
VALUES (
  'cpbac-v1.0.0',
  'Consent-Aware Purpose-Bound Access Control v1.0',
  'Deterministic server-side policy engine enforcing requester eligibility, organisation boundary, dataset status, dataset/consent purpose alignment, live un-withdrawn consent validity, duration bounds, sensitivity/ethics safeguards, and active governance approval.',
  '[
    {"code":"C1_ROLE_ELIGIBLE","name":"Requester Role & Account","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C2_ORG_BOUNDARY","name":"Organisation Boundary","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C3_DATASET_ACTIVE","name":"Dataset Availability","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C4_PURPOSE_ALLOWED","name":"Dataset Purpose Alignment","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C5_CONSENT_ACTIVE","name":"Live Un-Withdrawn Consent","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C6_CONSENT_PURPOSE","name":"Consent Purpose Compatibility","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C7_DURATION_LIMIT","name":"Consent Duration & Expiry","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C8_SENSITIVITY_GUARD","name":"Sensitivity & Ethics Safeguards","contexts":["pre_check","review_check","approval_gate","access_check"]},
    {"code":"C9_GOVERNANCE_APPROVAL","name":"Active Governance Approval","contexts":["access_check"]}
  ]'::jsonb,
  true
)
ON CONFLICT (version) DO NOTHING;

-- 5. Synthetic Datasets (Metadata Only — Zero Patient Records)
INSERT INTO public.datasets (
  id,
  organisation_id,
  health_domain_id,
  name,
  description,
  sensitivity_level,
  data_owner,
  permitted_purposes,
  consent_requirements,
  status
)
VALUES
  (
    '33333333-3333-4333-8333-333333333301',
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222201',
    'Synthetic Maternal Care Outcomes 2025',
    'Metadata summary for synthetic antenatal visit cadence, birth-outcome indicators, and postnatal follow-up aggregates across 6 community clinics. Contains no real patient data.',
    'high',
    'Maternal & Perinatal Health Directorate',
    ARRAY['maternal_health', 'public_health_surveillance', 'service_quality_improvement'],
    'Requires active maternal cohort consent, non-commercial purpose alignment, and documented IRB/ethics approval reference.',
    'active'
  ),
  (
    '33333333-3333-4333-8333-333333333302',
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222202',
    'Community Mental Health Utilisation (Synthetic)',
    'Metadata describing synthetic outpatient counselling referrals, wait-time distributions, and crisis-support follow-up summaries. Strictly governed due to high stigma sensitivity.',
    'restricted',
    'Community Mental Health Board',
    ARRAY['mental_health_outcomes', 'service_quality_improvement'],
    'Restricted dataset: requires explicit mental health community consent, ethics approval reference, and maximum 90-day access window.',
    'active'
  ),
  (
    '33333333-3333-4333-8333-333333333303',
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222203',
    'Primary Care Preventive Screening Aggregates',
    'Synthetic neighbourhood-level immunisation, hypertension screening, and preventive checkup coverage metadata suitable for community epidemiology and quality audits.',
    'moderate',
    'Community Primary Care Network',
    ARRAY['community_epidemiology', 'public_health_surveillance', 'service_quality_improvement'],
    'Permitted for non-commercial public-interest studies under general community health consent protocol.',
    'active'
  ),
  (
    '33333333-3333-4333-8333-333333333304',
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222203',
    'Draft Pilot: Adolescent Nutrition Survey Metadata',
    'Draft governance entry undergoing internal stewardship review prior to researcher publication.',
    'low',
    'Public Health Nutrition Team',
    ARRAY['community_epidemiology', 'public_health_surveillance'],
    'Pending community advisory panel consent finalisation.',
    'draft'
  )
ON CONFLICT (id) DO NOTHING;

-- 6. Synthetic Consent Records
INSERT INTO public.consent_records (
  id,
  organisation_id,
  dataset_id,
  consent_reference,
  permitted_purposes,
  prohibited_purposes,
  restrictions_summary,
  max_duration_days,
  requires_ethics_approval,
  effective_date,
  expiry_date,
  status,
  withdrawal_status
)
VALUES
  (
    '44444444-4444-4444-8444-444444444401',
    '11111111-1111-4111-8111-111111111111',
    '33333333-3333-4333-8333-333333333301',
    'CONSENT-MCH-2026-001',
    ARRAY['maternal_health', 'public_health_surveillance'],
    ARRAY['commercial_product_dev'],
    'Synthetic maternal cohort consent: aggregate analysis only, no commercial reuse, no re-identification attempts.',
    180,
    true,
    CURRENT_DATE - INTERVAL '30 days',
    CURRENT_DATE + INTERVAL '335 days',
    'active',
    'not_withdrawn'
  ),
  (
    '44444444-4444-4444-8444-444444444402',
    '11111111-1111-4111-8111-111111111111',
    '33333333-3333-4333-8333-333333333302',
    'CONSENT-MH-2026-001',
    ARRAY['mental_health_outcomes', 'service_quality_improvement'],
    ARRAY['commercial_product_dev', 'longitudinal_cohort_study'],
    'Synthetic mental health community protocol: strict IRB approval required; access capped at 90 days.',
    90,
    true,
    CURRENT_DATE - INTERVAL '15 days',
    CURRENT_DATE + INTERVAL '240 days',
    'active',
    'not_withdrawn'
  ),
  (
    '44444444-4444-4444-8444-444444444403',
    '11111111-1111-4111-8111-111111111111',
    '33333333-3333-4333-8333-333333333303',
    'CONSENT-GCH-2026-001',
    ARRAY['community_epidemiology', 'public_health_surveillance', 'service_quality_improvement'],
    ARRAY['commercial_product_dev'],
    'Synthetic general community health agreement: non-commercial public-interest research only.',
    365,
    false,
    CURRENT_DATE - INTERVAL '60 days',
    CURRENT_DATE + INTERVAL '305 days',
    'active',
    'not_withdrawn'
  ),
  (
    '44444444-4444-4444-8444-444444444404',
    '11111111-1111-4111-8111-111111111111',
    '33333333-3333-4333-8333-333333333301',
    'CONSENT-MCH-2025-LEGACY',
    ARRAY['maternal_health'],
    ARRAY['commercial_product_dev'],
    'Historical synthetic consent protocol from prior year — expired for demonstration of expiry handling.',
    120,
    true,
    CURRENT_DATE - INTERVAL '400 days',
    CURRENT_DATE - INTERVAL '35 days',
    'expired',
    'not_withdrawn'
  )
ON CONFLICT (organisation_id, consent_reference) DO NOTHING;

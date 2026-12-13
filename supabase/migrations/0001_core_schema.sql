-- ============================================================================
-- HealthCommons Migration 0001: Core Schema
-- Tables: organisations, profiles, health_domains, research_purposes, datasets
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Shared updated_at trigger function
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

-- ----------------------------------------------------------------------------
-- 1. organisations (multi-org ready tenant root; single default org in MVP)
-- ----------------------------------------------------------------------------
CREATE TABLE public.organisations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(btrim(name)) >= 2),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  description text,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Ensure at most one default organisation exists for MVP self-registration
CREATE UNIQUE INDEX idx_organisations_single_default
  ON public.organisations (is_default)
  WHERE is_default = true;

CREATE TRIGGER trg_organisations_updated_at
  BEFORE UPDATE ON public.organisations
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 2. profiles (1:1 extension of auth.users)
-- ----------------------------------------------------------------------------
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  email text NOT NULL,
  full_name text NOT NULL CHECK (char_length(btrim(full_name)) >= 2),
  affiliation text,
  job_title text,
  role text NOT NULL DEFAULT 'researcher'
    CHECK (role IN ('org_admin', 'governance_reviewer', 'researcher')),
  can_final_approve boolean NOT NULL DEFAULT false,
  account_status text NOT NULL DEFAULT 'active'
    CHECK (account_status IN ('active', 'suspended')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_profiles_org_id
  ON public.profiles USING btree (organisation_id);

CREATE INDEX idx_profiles_org_role
  ON public.profiles USING btree (organisation_id, role);

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 3. health_domains (configurable dataset categories per organisation)
-- ----------------------------------------------------------------------------
CREATE TABLE public.health_domains (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  code text NOT NULL CHECK (code ~ '^[a-z0-9]+(?:_[a-z0-9]+)*$'),
  name text NOT NULL CHECK (char_length(btrim(name)) >= 2),
  description text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_health_domains_org_code UNIQUE (organisation_id, code)
);

CREATE INDEX idx_health_domains_org_active
  ON public.health_domains USING btree (organisation_id, is_active);

CREATE TRIGGER trg_health_domains_updated_at
  BEFORE UPDATE ON public.health_domains
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 4. research_purposes (controlled vocabulary for deterministic policy rules)
-- ----------------------------------------------------------------------------
CREATE TABLE public.research_purposes (
  code text PRIMARY KEY CHECK (code ~ '^[a-z0-9]+(?:_[a-z0-9]+)*$'),
  label text NOT NULL CHECK (char_length(btrim(label)) >= 2),
  description text NOT NULL CHECK (char_length(btrim(description)) >= 5),
  is_commercial boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 5. datasets (governance metadata registry only — no patient records)
-- ----------------------------------------------------------------------------
CREATE TABLE public.datasets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES public.organisations(id) ON DELETE RESTRICT,
  health_domain_id uuid NOT NULL REFERENCES public.health_domains(id) ON DELETE RESTRICT,
  name text NOT NULL CHECK (char_length(btrim(name)) >= 3),
  description text NOT NULL CHECK (char_length(btrim(description)) >= 10),
  sensitivity_level text NOT NULL
    CHECK (sensitivity_level IN ('low', 'moderate', 'high', 'restricted')),
  data_owner text NOT NULL CHECK (char_length(btrim(data_owner)) >= 2),
  permitted_purposes text[] NOT NULL
    CHECK (cardinality(permitted_purposes) >= 1),
  consent_requirements text NOT NULL CHECK (char_length(btrim(consent_requirements)) >= 5),
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'active', 'suspended', 'archived')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_datasets_org_status
  ON public.datasets USING btree (organisation_id, status);

CREATE INDEX idx_datasets_domain
  ON public.datasets USING btree (health_domain_id);

CREATE INDEX idx_datasets_purposes_gin
  ON public.datasets USING gin (permitted_purposes);

CREATE TRIGGER trg_datasets_updated_at
  BEFORE UPDATE ON public.datasets
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Validate dataset health_domain belongs to same org & purposes exist in catalog
CREATE OR REPLACE FUNCTION public.validate_dataset_integrity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_domain_org uuid;
  v_invalid_purpose text;
BEGIN
  SELECT hd.organisation_id
    INTO v_domain_org
    FROM public.health_domains hd
   WHERE hd.id = NEW.health_domain_id;

  IF v_domain_org IS NULL OR v_domain_org <> NEW.organisation_id THEN
    RAISE EXCEPTION 'Selected health domain does not belong to this organisation.'
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  SELECT p
    INTO v_invalid_purpose
    FROM unnest(NEW.permitted_purposes) AS p
   WHERE NOT EXISTS (
     SELECT 1 FROM public.research_purposes rp WHERE rp.code = p
   )
   LIMIT 1;

  IF v_invalid_purpose IS NOT NULL THEN
    RAISE EXCEPTION 'Unknown research purpose code: %', v_invalid_purpose
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_datasets_validate_integrity
  BEFORE INSERT OR UPDATE ON public.datasets
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_dataset_integrity();

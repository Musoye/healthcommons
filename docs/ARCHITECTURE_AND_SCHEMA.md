# HealthCommons — Technical Architecture & Database Specification

This document complements [PRD.md](PRD.md) with the concrete technical architecture diagram, Entity Relationship Diagram (ERD), PostgreSQL table definitions, Row Level Security (RLS) strategy, RPC contracts, and Policy Evaluation Engine specification.

---

## 1. Technical Architecture Diagram

HealthCommons uses a clean two-tier architecture: a static Vue 3 TypeScript SPA communicating directly with Supabase (Auth, PostgREST, and PostgreSQL). All security boundaries, policy evaluation rules, and audit logging execute inside PostgreSQL—requiring zero separate backend servers, queues, or microservices.

```mermaid
flowchart TB
    subgraph Client["Frontend SPA (Vue 3 + Vite + TypeScript + Tailwind CSS v4)"]
        UI["Role-Aware UI Views<br/>(Researcher & Governance Workspaces)"]
        Router["Vue Router<br/>(UX Navigation Guards)"]
        Services["Typed Supabase Client Layer<br/>(@supabase/supabase-js + Anon Key Only)"]
        UI --> Router
        UI --> Services
    end

    subgraph Supabase["Supabase Platform"]
        Auth["Supabase Auth<br/>(Email/Password + Signed JWT)"]
        API["PostgREST API Gateway<br/>(Table Queries & RPC Endpoints)"]

        subgraph Postgres["PostgreSQL Database (Authoritative Security Boundary)"]
            RLS["Row Level Security (RLS)<br/>Org, Role & Ownership Policies"]
            Helpers["SECURITY DEFINER Helpers<br/>(current_user_org_id, current_user_role)"]
            RPCs["Transactional Governance RPCs<br/>(submit, review, approve, reject, revoke, verify_access)"]
            Engine["Policy Evaluation Engine<br/>(evaluate_access_policy — cpbac-v1.0.0)"]
            Triggers["Audit & Protection Triggers<br/>(profile guard, dataset/consent audit, immutability)"]
            Tables["11 Core Tables<br/>(organisations, profiles, datasets, consents,<br/>requests, decisions, evaluations, audit_logs)"]
        end
    end

    Services -->|"Auth Requests"| Auth
    Auth -->|"JWT Claims"| API
    Services -->|"HTTPS + User JWT"| API
    API --> RLS
    API --> RPCs
    RLS --> Helpers
    RLS --> Tables
    RPCs --> Engine
    Engine --> Tables
    RPCs --> Tables
    Tables --> Triggers
    Triggers --> Tables
```

### Architectural Invariants
1. **No Service-Role Key in Frontend:** The Vue SPA uses only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
2. **Server-Side Enforcement:** Vue Router checks improve UX only; PostgreSQL RLS and RPCs enforce every security rule independently.
3. **Atomic Governance Transitions:** Approval, rejection, revocation, role assignment, and simulated access verification run inside single PostgreSQL transactions that evaluate policy, mutate state, and write immutable audit entries together.
4. **Multi-Org Ready:** Every domain table carries `organisation_id`, keeping single-org deployment simple while enabling multi-org expansion without schema rewrites.

---

## 2. Entity Relationship Diagram

```mermaid
erDiagram
    organisations ||--o{ profiles : "has members"
    organisations ||--o{ health_domains : "configures"
    organisations ||--o{ datasets : "stewards"
    organisations ||--o{ consent_records : "governs"
    organisations ||--o{ access_requests : "receives"
    organisations ||--o{ audit_logs : "records"

    health_domains ||--o{ datasets : "categorises"
    profiles ||--o{ datasets : "creates"
    datasets ||--o{ consent_records : "governed by"
    profiles ||--o{ consent_records : "manages"

    datasets ||--o{ access_requests : "targeted by"
    profiles ||--o{ access_requests : "submits (requester)"
    research_purposes ||--o{ access_requests : "classifies"

    access_requests ||--o{ review_decisions : "has decisions"
    profiles ||--o{ review_decisions : "records (reviewer)"

    access_requests ||--o{ policy_evaluations : "evaluated by"
    policy_versions ||--o{ policy_evaluations : "uses version"
    profiles ||--o{ policy_evaluations : "triggered by"

    profiles ||--o{ audit_logs : "actor"

    organisations {
        uuid id PK
        text name
        text slug UK
        text description
        boolean is_default
        timestamptz created_at
    }

    profiles {
        uuid id PK "FK -> auth.users"
        uuid organisation_id FK
        text full_name
        text email
        text affiliation
        text role "org_admin | governance_reviewer | researcher"
        boolean can_final_approve
        text account_status "active | suspended"
        timestamptz created_at
    }

    health_domains {
        uuid id PK
        uuid organisation_id FK
        text code
        text name
        text description
        boolean is_active
    }

    research_purposes {
        text code PK
        text label
        text description
        boolean is_commercial
        boolean is_active
    }

    datasets {
        uuid id PK
        uuid organisation_id FK
        uuid health_domain_id FK
        text name
        text description
        text sensitivity_level "low | moderate | high | restricted"
        text data_owner
        text[] permitted_purposes
        text consent_requirements
        text status "draft | active | suspended | archived"
        uuid created_by FK
        timestamptz created_at
    }

    consent_records {
        uuid id PK
        uuid organisation_id FK
        uuid dataset_id FK
        text consent_reference
        text[] permitted_purposes
        text[] prohibited_purposes
        text restrictions_summary
        int max_duration_days
        boolean requires_ethics_approval
        date effective_date
        date expiry_date
        text status "pending | active | expired | suspended"
        text withdrawal_status "not_withdrawn | partially_withdrawn | withdrawn"
        text withdrawal_reason
        timestamptz withdrawn_at
        uuid created_by FK
    }

    access_requests {
        uuid id PK
        uuid organisation_id FK
        uuid dataset_id FK
        uuid requester_id FK
        text project_title
        text project_summary
        text intended_purpose FK
        text purpose_justification
        text requested_data_scope
        int duration_days
        text ethics_approval_ref
        text status "pending | under_review | approved | rejected | revoked | expired | withdrawn"
        text decision_summary
        timestamptz approved_at
        timestamptz approved_expires_at
        timestamptz created_at
    }

    review_decisions {
        uuid id PK
        uuid organisation_id FK
        uuid request_id FK
        uuid reviewer_id FK
        text decision_type "recommend_approve | recommend_reject | request_changes | approved | rejected | revoked"
        text rationale
        uuid policy_evaluation_id FK
        timestamptz created_at
    }

    policy_versions {
        text version PK
        text name
        text description
        jsonb rules_spec
        boolean is_active
        timestamptz created_at
    }

    policy_evaluations {
        uuid id PK
        uuid organisation_id FK
        uuid request_id FK
        text policy_version FK
        text evaluation_context "pre_check | review_check | approval_gate | access_check"
        text decision "ALLOW | DENY"
        text reason
        jsonb passed_conditions
        jsonb failed_conditions
        uuid evaluated_by FK
        timestamptz evaluated_at
    }

    audit_logs {
        uuid id PK
        uuid organisation_id FK
        uuid actor_id FK
        text actor_role
        text action
        text entity_type
        uuid entity_id
        text summary
        jsonb details
        timestamptz created_at
    }
```

---

## 3. Database Table Specification

All tables live in the `public` schema, use UUID primary keys via `gen_random_uuid()`, and include `created_at` (and `updated_at` where mutable) in `timestamptz`.

### 3.1 `organisations`
Tenant root enabling single-org MVP deployment and future multi-org scaling.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | Organisation identifier |
| `name` | `text` | No | `CHECK (length(trim(name)) >= 2)` | Display name (e.g., Metro Community Health Trust) |
| `slug` | `text` | No | `UNIQUE`, lowercase slug regex | Stable machine identifier |
| `description` | `text` | Yes | `NULL` | Optional org summary |
| `is_default` | `boolean` | No | `DEFAULT false` | Partial unique index guarantees at most one default org (`WHERE is_default = true`) |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |
| `updated_at` | `timestamptz` | No | `DEFAULT now()` | Updated by trigger |

### 3.2 `profiles`
1:1 extension of `auth.users`. Populated exclusively via trigger on `auth.users`.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK REFERENCES auth.users(id) ON DELETE CASCADE` | Matches Supabase Auth user UUID |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | Indexed (`idx_profiles_org_id`) |
| `email` | `text` | No | | Mirrored from `auth.users.email` for display |
| `full_name` | `text` | No | `CHECK (length(trim(full_name)) >= 2)` | Display name |
| `affiliation` | `text` | Yes | `NULL` | University, clinic, or department |
| `job_title` | `text` | Yes | `NULL` | Optional title |
| `role` | `text` | No | `DEFAULT 'researcher' CHECK (role IN ('org_admin','governance_reviewer','researcher'))` | Protected from direct client `UPDATE` |
| `can_final_approve` | `boolean` | No | `DEFAULT false` | Only relevant to `governance_reviewer`; protected from direct client `UPDATE` |
| `account_status` | `text` | No | `DEFAULT 'active' CHECK (account_status IN ('active','suspended'))` | Protected from direct client `UPDATE` |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |
| `updated_at` | `timestamptz` | No | `DEFAULT now()` | |

**Indexes:** `idx_profiles_org_id (organisation_id)`, `idx_profiles_org_role (organisation_id, role)`.

### 3.3 `health_domains`
Configurable health domain categories (avoids hardcoding separate applications per domain).

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | |
| `code` | `text` | No | `UNIQUE (organisation_id, code)` | e.g., `mental_health`, `maternal_child_health`, `general_community_health` |
| `name` | `text` | No | | Display name |
| `description` | `text` | Yes | `NULL` | |
| `is_active` | `boolean` | No | `DEFAULT true` | Soft-disable without breaking existing datasets |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |

### 3.4 `research_purposes`
Global controlled vocabulary of research purposes enabling deterministic policy evaluation.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `code` | `text` | No | `PK` | e.g., `maternal_health`, `mental_health_outcomes`, `community_epidemiology`, `service_quality_improvement`, `public_health_surveillance`, `longitudinal_cohort_study`, `commercial_product_dev` |
| `label` | `text` | No | | Human-readable label |
| `description` | `text` | No | | Clear scope explanation for researchers & reviewers |
| `is_commercial` | `boolean` | No | `DEFAULT false` | Flags commercial use clearly in UI & future rules |
| `is_active` | `boolean` | No | `DEFAULT true` | |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |

### 3.5 `datasets`
Metadata-only registry of health datasets. **No patient records or file blobs.**

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | Indexed |
| `health_domain_id` | `uuid` | No | `FK REFERENCES health_domains(id)` | Indexed |
| `name` | `text` | No | `CHECK (length(trim(name)) >= 3)` | Dataset title |
| `description` | `text` | No | `CHECK (length(trim(description)) >= 10)` | Scope, cohort summary (synthetic metadata) |
| `sensitivity_level` | `text` | No | `CHECK (sensitivity_level IN ('low','moderate','high','restricted'))` | Drives sensitivity guardrails |
| `data_owner` | `text` | No | | Responsible clinical/community unit |
| `permitted_purposes` | `text[]` | No | `DEFAULT '{}' CHECK (cardinality(permitted_purposes) >= 1)` | Array of `research_purposes.code` values |
| `consent_requirements` | `text` | No | | Human-readable governance & consent notes |
| `status` | `text` | No | `DEFAULT 'draft' CHECK (status IN ('draft','active','suspended','archived'))` | Only `active` visible to researchers |
| `created_by` | `uuid` | No | `FK REFERENCES profiles(id)` | |
| `updated_by` | `uuid` | Yes | `FK REFERENCES profiles(id)` | |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |
| `updated_at` | `timestamptz` | No | `DEFAULT now()` | |

**Indexes:** `idx_datasets_org_status (organisation_id, status)`, `idx_datasets_domain (health_domain_id)`, `idx_datasets_purposes GIN (permitted_purposes)`.

### 3.6 `consent_records`
Synthetic governance consent records linked to datasets.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | Indexed |
| `dataset_id` | `uuid` | No | `FK REFERENCES datasets(id) ON DELETE RESTRICT` | Indexed |
| `consent_reference` | `text` | No | `UNIQUE (organisation_id, consent_reference)` | e.g., `CONSENT-MCH-2026-001` |
| `permitted_purposes` | `text[]` | No | `CHECK (cardinality(permitted_purposes) >= 1)` | Controlled purpose codes |
| `prohibited_purposes` | `text[]` | No | `DEFAULT '{}'` | Explicit exclusions |
| `restrictions_summary` | `text` | Yes | `NULL` | Human-readable restrictions (e.g., no commercial use, aggregate only) |
| `max_duration_days` | `integer` | Yes | `CHECK (max_duration_days IS NULL OR max_duration_days > 0)` | Caps allowed request duration |
| `requires_ethics_approval` | `boolean` | No | `DEFAULT false` | Enforced in policy rule `C8` |
| `effective_date` | `date` | No | | Consent start date |
| `expiry_date` | `date` | Yes | `CHECK (expiry_date IS NULL OR expiry_date >= effective_date)` | Optional end date |
| `status` | `text` | No | `DEFAULT 'active' CHECK (status IN ('pending','active','expired','suspended'))` | |
| `withdrawal_status` | `text` | No | `DEFAULT 'not_withdrawn' CHECK (withdrawal_status IN ('not_withdrawn','partially_withdrawn','withdrawn'))` | |
| `withdrawal_reason` | `text` | Yes | `NULL` | Mandatory when `withdrawal_status = 'withdrawn'` (CHECK constraint) |
| `withdrawn_at` | `timestamptz` | Yes | `NULL` | Set when withdrawn |
| `created_by` | `uuid` | No | `FK REFERENCES profiles(id)` | |
| `updated_by` | `uuid` | Yes | `FK REFERENCES profiles(id)` | |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |
| `updated_at` | `timestamptz` | No | `DEFAULT now()` | |

**Indexes:** `idx_consents_dataset_active (dataset_id, status, withdrawal_status)`, `idx_consents_org_id (organisation_id)`.

### 3.7 `access_requests`
Researcher requests for dataset access. State transitions are controlled via RPCs.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | Derived from dataset org |
| `dataset_id` | `uuid` | No | `FK REFERENCES datasets(id)` | Indexed |
| `requester_id` | `uuid` | No | `FK REFERENCES profiles(id)` | Set to `auth.uid()` on submit |
| `project_title` | `text` | No | `CHECK (length(trim(project_title)) >= 5)` | |
| `project_summary` | `text` | No | `CHECK (length(trim(project_summary)) >= 20)` | Research overview |
| `intended_purpose` | `text` | No | `FK REFERENCES research_purposes(code)` | Controlled purpose code |
| `purpose_justification` | `text` | No | `CHECK (length(trim(purpose_justification)) >= 20)` | Why this dataset is needed |
| `requested_data_scope` | `text` | No | `CHECK (length(trim(requested_data_scope)) >= 10)` | Requested fields/aggregates |
| `duration_days` | `integer` | No | `CHECK (duration_days BETWEEN 1 AND 730)` | Expected access window |
| `ethics_approval_ref` | `text` | Yes | `NULL` | IRB / ethics approval ID if applicable |
| `status` | `text` | No | `DEFAULT 'pending' CHECK (status IN ('pending','under_review','approved','rejected','revoked','expired','withdrawn'))` | |
| `decision_summary` | `text` | Yes | `NULL` | Latest final decision rationale |
| `decided_by` | `uuid` | Yes | `FK REFERENCES profiles(id)` | Final decision actor |
| `decided_at` | `timestamptz` | Yes | `NULL` | |
| `approved_expires_at` | `timestamptz` | Yes | `NULL` | Computed on approval; capped by consent expiry |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |
| `updated_at` | `timestamptz` | No | `DEFAULT now()` | |

**Indexes:** `idx_requests_org_status (organisation_id, status, created_at DESC)`, `idx_requests_requester (requester_id, created_at DESC)`, `idx_requests_dataset (dataset_id)`.

### 3.8 `review_decisions`
Chronological governance decision & recommendation history per request.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | |
| `request_id` | `uuid` | No | `FK REFERENCES access_requests(id) ON DELETE CASCADE` | Indexed |
| `reviewer_id` | `uuid` | No | `FK REFERENCES profiles(id)` | |
| `decision_type` | `text` | No | `CHECK (decision_type IN ('recommend_approve','recommend_reject','request_changes','approved','rejected','revoked'))` | |
| `rationale` | `text` | No | `CHECK (length(trim(rationale)) >= 10)` | Mandatory written reason |
| `policy_evaluation_id` | `uuid` | Yes | `FK REFERENCES policy_evaluations(id)` | Links decision to exact policy evaluation snapshot |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | Append-only |

### 3.9 `policy_versions`
Catalog of policy engine versions (enables future research comparison against RBAC/ABAC baselines).

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `version` | `text` | No | `PK` | e.g., `cpbac-v1.0.0` |
| `name` | `text` | No | | e.g., `Consent-Aware Purpose-Bound Access Control v1` |
| `description` | `text` | No | | Scope and rule semantics |
| `rules_spec` | `jsonb` | No | | Ordered array documenting C1–C9 rule definitions |
| `is_active` | `boolean` | No | `DEFAULT true` | |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | |

### 3.10 `policy_evaluations`
Immutable snapshot of every policy evaluation run.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | |
| `request_id` | `uuid` | No | `FK REFERENCES access_requests(id) ON DELETE CASCADE` | Indexed |
| `policy_version` | `text` | No | `FK REFERENCES policy_versions(version)` | |
| `evaluation_context` | `text` | No | `CHECK (evaluation_context IN ('pre_check','review_check','approval_gate','access_check'))` | |
| `decision` | `text` | No | `CHECK (decision IN ('ALLOW','DENY'))` | |
| `reason` | `text` | No | | Human-readable summary |
| `passed_conditions` | `jsonb` | No | `DEFAULT '[]'::jsonb` | Array of `{ code, name, detail }` |
| `failed_conditions` | `jsonb` | No | `DEFAULT '[]'::jsonb` | Array of `{ code, name, detail, severity }` |
| `evaluated_by` | `uuid` | Yes | `FK REFERENCES profiles(id)` | Null if system-triggered |
| `evaluated_at` | `timestamptz` | No | `DEFAULT now()` | |

**Indexes:** `idx_policy_evals_request (request_id, evaluated_at DESC)`.

### 3.11 `audit_logs`
Append-only, tamper-resistant governance ledger.

| Column | Type | Null | Default / Constraint | Notes |
| --- | --- | :---: | --- | --- |
| `id` | `uuid` | No | `PK DEFAULT gen_random_uuid()` | |
| `organisation_id` | `uuid` | No | `FK REFERENCES organisations(id)` | Indexed |
| `actor_id` | `uuid` | Yes | `FK REFERENCES profiles(id)` | Null only for system seed |
| `actor_role` | `text` | No | | Captured at event time (survives later role changes) |
| `action` | `text` | No | | Dot-namespaced action (e.g., `consent.withdrawn`, `access.denied`) |
| `entity_type` | `text` | No | `CHECK (entity_type IN ('dataset','consent_record','access_request','review_decision','policy_evaluation','profile'))` | |
| `entity_id` | `uuid` | No | | Target record UUID |
| `summary` | `text` | No | | Concise human-readable description |
| `details` | `jsonb` | No | `DEFAULT '{}'::jsonb` | Structured payload (decision, reason, policy version, changed fields) |
| `created_at` | `timestamptz` | No | `DEFAULT now()` | Indexed DESC |

**Indexes:** `idx_audit_org_created (organisation_id, created_at DESC)`, `idx_audit_entity (entity_type, entity_id)`, `idx_audit_action (organisation_id, action)`, `idx_audit_actor (actor_id, created_at DESC)`.

---

## 4. RLS Policy and RPC Security Matrix

### 4.1 `SECURITY DEFINER` Helper Functions
Following official Supabase RLS performance guidance, helper functions are marked `STABLE SECURITY DEFINER` with `SET search_path = ''` and wrapped inside `(SELECT ...)` in every policy so Postgres caches them once per statement (preventing `auth_rls_initplan` and recursive RLS joins):

- `public.current_user_org_id() RETURNS uuid`
- `public.current_user_role() RETURNS text`
- `public.current_user_can_approve() RETURNS boolean`
- `public.is_org_admin() RETURNS boolean`
- `public.is_governance_staff() RETURNS boolean` (`role IN ('org_admin', 'governance_reviewer')`)

### 4.2 Table-Level RLS Policy Matrix

| Table | `SELECT` | `INSERT` | `UPDATE` | `DELETE` |
| --- | --- | --- | --- | --- |
| `organisations` | Members of that org | Denied (seed/admin SQL only) | `org_admin` of that org | Denied |
| `profiles` | Own row OR `is_governance_staff()` in same org | Trigger on `auth.users` only | Own row only (`BEFORE UPDATE` trigger blocks changes to `role`, `organisation_id`, `can_final_approve`, `account_status`) | Denied |
| `health_domains` | Same org | `org_admin` in same org | `org_admin` in same org | Denied (soft-disable via `is_active`) |
| `research_purposes` | Any `authenticated` user | Denied (seeded/migrations) | Denied | Denied |
| `datasets` | Same org AND (`status = 'active'` OR `is_governance_staff()`) | `org_admin` in same org | `org_admin` in same org | Denied (use `archived`) |
| `consent_records` | `is_governance_staff()` in same org | `org_admin` in same org | `org_admin` in same org | Denied (use `withdrawn`/`expired`) |
| `access_requests` | `is_governance_staff()` in same org OR `requester_id = (SELECT auth.uid())` | Via RPC `submit_access_request()` only (no direct client `INSERT`) | Via governance/withdraw RPCs only (no direct client `UPDATE`) | Denied |
| `review_decisions` | `is_governance_staff()` in same org OR requester of linked request | Via RPCs only | Denied (immutable) | Denied (immutable) |
| `policy_versions` | Any `authenticated` user | Denied (migrations) | Denied | Denied |
| `policy_evaluations` | `is_governance_staff()` in same org OR requester of linked request | Via `evaluate_access_policy()` RPC only | Denied (immutable) | Denied (immutable) |
| `audit_logs` | `org_admin`: all org rows; `governance_reviewer`: org rows excluding `entity_type = 'profile'`; `researcher`: rows where `actor_id = (SELECT auth.uid())` OR `entity_type = 'access_request'` for own request | Internal triggers & RPCs only (**no client INSERT**) | **Denied** (RLS + `REVOKE UPDATE` + trigger) | **Denied** (RLS + `REVOKE DELETE` + trigger) |

### 4.3 Safe Researcher Consent Summary View / RPC
Researchers need to know whether an active dataset has active consent and which purposes are covered, without exposing internal consent governance notes:
- `public.get_dataset_consent_summary(p_dataset_id uuid)` (`STABLE SECURITY DEFINER`): returns `{ has_active_consent, active_consent_count, covered_purposes, max_duration_days, requires_ethics_approval, earliest_expiry_date }` for `active` datasets in the caller's organisation.

### 4.4 Authoritative Transactional RPCs (`SECURITY DEFINER`)

All state-changing governance operations execute through audited RPCs with explicit `auth.uid()` checks and `SET search_path = ''`:

| RPC Signature | Authorised Caller | Behaviour & Guarantees |
| --- | --- | --- |
| `submit_access_request(p_dataset_id, p_project_title, p_project_summary, p_intended_purpose, p_purpose_justification, p_requested_data_scope, p_duration_days, p_ethics_approval_ref)` | Active `researcher` | Verifies dataset is `active` in caller's org; inserts `access_requests` (`status = 'pending'`); runs `evaluate_access_policy(id, 'pre_check')`; writes `request.submitted` audit log; returns request + evaluation. |
| `withdraw_access_request(p_request_id, p_reason)` | Requester (`requester_id = auth.uid()`) | Allows transition only from `pending` → `withdrawn`; writes `request.withdrawn` audit log. |
| `start_request_review(p_request_id)` | `org_admin` or `governance_reviewer` | Transitions `pending` → `under_review`; runs `evaluate_access_policy(id, 'review_check')`; writes `request.under_review` audit log. |
| `record_review_recommendation(p_request_id, p_decision_type, p_rationale)` | `org_admin` or `governance_reviewer` | Validates `decision_type IN ('recommend_approve','recommend_reject','request_changes')`; runs `evaluate_access_policy(id, 'review_check')`; inserts `review_decisions`; sets status to `under_review` if `pending`; writes `review.recommended` audit log. |
| `finalize_access_request(p_request_id, p_action, p_rationale)` | `org_admin` OR (`governance_reviewer` with `can_final_approve = true`) | `p_action IN ('approved','rejected','revoked')`. **If `'approved'`:** executes `evaluate_access_policy(id, 'approval_gate')`; **aborts approval if `decision = 'DENY'`** (still recording the evaluation snapshot via helper or returning structured failure payload); computes `approved_expires_at` capped by consent expiry; inserts `review_decisions`; updates `access_requests`; writes `request.approved`/`rejected`/`revoked` audit log. |
| `evaluate_access_policy(p_request_id, p_context)` | Governance staff (any org request) OR requester (own request, `access_check` only) | Evaluates `cpbac-v1.0.0` rules C1–C8 (and C9 for `access_check`); inserts immutable `policy_evaluations` row; writes `policy.evaluated` (or `access.allowed`/`access.denied` when `p_context = 'access_check'`) audit log; returns structured JSON result. |
| `update_member_governance_role(p_target_user_id, p_new_role, p_can_final_approve)` | `org_admin` (same org) | Prevents demoting the last remaining `org_admin`; updates `profiles` safely; writes `permission.role_changed` / `permission.authority_changed` audit log. |

> **Important Transaction Note on Failed Approvals:** In PostgreSQL, if an RPC raises an unhandled `EXCEPTION`, the entire transaction rolls back—including any `policy_evaluations` or `audit_logs` insert made inside that transaction! Therefore, when `finalize_access_request(..., 'approved', ...)` encounters a `DENY` from `evaluate_access_policy`, it should **not** throw an exception that discards the audit trail; instead, it should **leave `access_requests.status` unchanged**, commit the `policy_evaluations` + `policy.evaluated` audit log, and return `{ applied: false, decision: 'DENY', evaluation: ... }` to the UI! That preserves full auditability of blocked approval attempts.

---

## 5. Access Request State Machine

```mermaid
stateDiagram-v2
    [*] --> pending : Researcher submits request
    pending --> withdrawn : Researcher withdraws
    pending --> under_review : Reviewer opens or recommends
    pending --> approved : Authorised approver + CPBAC ALLOW
    pending --> rejected : Authorised approver rejects
    under_review --> approved : Authorised approver + CPBAC ALLOW
    under_review --> rejected : Authorised approver rejects
    approved --> revoked : Authorised approver revokes
    approved --> expired : approved_expires_at elapsed
```

*Note: Even while an `access_requests` row remains `approved`, a live `access_check` returns `DENY` immediately if the dataset is suspended/archived or all matching consent records expire or are withdrawn.*

---

## 6. Policy Engine Rule Specification (`cpbac-v1.0.0`)

| Order | Code | Inputs Inspected | Pass Criteria | Failure Message Template |
| :---: | --- | --- | --- | --- |
| 1 | `C1_ROLE_ELIGIBLE` | `profiles.role`, `profiles.account_status` | `account_status = 'active'` AND `role = 'researcher'` | `Requester account is inactive or lacks eligible researcher role.` |
| 2 | `C2_ORG_BOUNDARY` | `profiles.organisation_id`, `datasets.organisation_id`, `access_requests.organisation_id` | All three UUIDs match | `Request crosses organisation boundary without federation policy.` |
| 3 | `C3_DATASET_ACTIVE` | `datasets.status` | `status = 'active'` | `Dataset is currently '<status>' and not open for access.` |
| 4 | `C4_PURPOSE_ALLOWED` | `access_requests.intended_purpose`, `datasets.permitted_purposes` | `intended_purpose = ANY(datasets.permitted_purposes)` | `Purpose '<purpose>' is not permitted by dataset '<dataset>'.` |
| 5 | `C5_CONSENT_ACTIVE` | `consent_records` for `dataset_id` | `>= 1` row with `status = 'active'`, `withdrawal_status = 'not_withdrawn'`, `effective_date <= CURRENT_DATE`, `(expiry_date IS NULL OR expiry_date >= CURRENT_DATE)` | `No active, un-withdrawn consent record exists for this dataset.` |
| 6 | `C6_CONSENT_PURPOSE` | Active consents from C5, `intended_purpose` | `>= 1` active consent has `intended_purpose = ANY(permitted_purposes)` AND `NOT (intended_purpose = ANY(prohibited_purposes))` | `Active consent records do not permit purpose '<purpose>' (or explicitly prohibit it).` |
| 7 | `C7_DURATION_LIMIT` | Matching consents from C6, `duration_days` | `>= 1` purpose-matching active consent satisfies `(max_duration_days IS NULL OR duration_days <= max_duration_days)` AND `(expiry_date IS NULL OR (CURRENT_DATE + duration_days) <= expiry_date)` | `Requested duration (<n> days) exceeds consent limit or expiry date.` |
| 8 | `C8_SENSITIVITY_GUARD` | `datasets.sensitivity_level`, matching consent `requires_ethics_approval`, `ethics_approval_ref` | If `sensitivity_level IN ('high','restricted')` OR `requires_ethics_approval = true`, then `length(trim(coalesce(ethics_approval_ref,''))) >= 3` | `High/restricted sensitivity or consent policy requires a valid ethics approval reference.` |
| 9 | `C9_GOVERNANCE_APPROVAL` | `access_requests.status`, `approved_expires_at` *(evaluated only when `context = 'access_check'`)* | `status = 'approved'` AND `(approved_expires_at IS NULL OR approved_expires_at > NOW())` | `Request does not hold an active, non-expired governance approval (current status: '<status>').` |

### Extension Path for Post-MVP Research Evaluation
In a subsequent research benchmark script (SQL or Vitest), two comparator functions—`evaluate_policy_rbac_baseline(request_id)` (checks only `C1` + `C3`) and `evaluate_policy_abac_basic(request_id)` (checks `C1` + `C2` + `C3` + `C9` without live consent checks `C5`–`C7`)—can be executed against the exact same seeded requests and logged under `policy_versions` (`rbac-baseline-v1`, `abac-basic-v1`, `cpbac-v1.0.0`) for direct comparative tables.

# HealthCommons — Delivery Plan, Prioritisation Matrix & Folder Structure

This document operationalises [PRD.md](PRD.md) and [ARCHITECTURE_AND_SCHEMA.md](ARCHITECTURE_AND_SCHEMA.md) into a prioritised feature matrix, a clean repository structure, and 10 small, testable development milestones.

---

## 1. Feature Prioritisation Matrix

Prioritisation uses **MoSCoW** (`Must`, `Should`, `Could`, `Won't` for MVP) paired with Governance/Research Value and Engineering Effort.

| ID | Feature / Capability | Module | Priority | Value | Effort | Target Milestone |
| --- | --- | :---: | :---: | :---: | :---: | :---: |
| F01 | Project scaffold, Tailwind v4 design tokens, accessible base UI components | Core | **Must** | High | Low | M1 |
| F02 | 11-table PostgreSQL schema, indexes, controlled vocabularies, synthetic seed | Core | **Must** | High | Medium | M2 |
| F03 | Email/password Auth, auto-profile trigger, role-aware navigation & layouts | A | **Must** | High | Medium | M3 |
| F04 | RLS policies & `SECURITY DEFINER` helpers on all tables (zero client trust) | A–F | **Must** | Critical | Medium | M2–M3 |
| F05 | Dataset Registry CRUD, multi-domain categorisation, status lifecycle, filters | B | **Must** | High | Medium | M4 |
| F06 | Synthetic Consent Registry CRUD, purpose/duration constraints, withdrawal workflow | C | **Must** | High | Medium | M5 |
| F07 | Researcher Dataset Catalogue + Safe Consent Summary | B/C/D | **Must** | High | Low | M4–M5 |
| F08 | Structured Research Access Request submission, My Requests & withdrawal | D | **Must** | High | Medium | M6 |
| F09 | PostgreSQL Policy Evaluation Engine (`cpbac-v1.0.0`, C1–C9) + Policy Inspector UI | E | **Must** | Critical | High | M7 |
| F10 | Governance Review Queue, recommendations, policy-gated Approve/Reject/Revoke RPCs | E | **Must** | Critical | Medium | M8 |
| F11 | Simulated Live Access Verification (`access_check`) proving dynamic consent withdrawal | E | **Must** | Critical | Low | M8 |
| F12 | Immutable Audit History (triggers + RPC logging + filterable Audit Explorer UI) | F | **Must** | High | Medium | M9 |
| F13 | Admin Team & Roles management (`governance_reviewer` & `can_final_approve` RPC) | A | **Should** | Medium | Low | M3 / M8 |
| F14 | Configurable Health Domain creation by `org_admin` in UI | B | **Should** | Medium | Low | M4 |
| F15 | Automated SQL/Vitest RLS & Policy Scenario Verification Suite | QA | **Should** | High | Medium | M10 |
| F16 | RBAC vs. ABAC vs. CPBAC comparative evaluation script & CSV export | Research | **Could** | High (Research) | Medium | Post-MVP |
| F17 | Multi-organisation onboarding & cross-org request federation | Platform | **Won't** | Medium | High | Post-MVP |
| F18 | Email notifications / webhooks / external SSO / real EHR connectors | Platform | **Won't** | Low (MVP) | High | Post-MVP |

---

## 2. Proposed Repository Folder Structure

Designed to stay flat, predictable, and easy for a small team to navigate:

```text
healthcommons/
├── docs/
│   ├── PRD.md
│   ├── ARCHITECTURE_AND_SCHEMA.md
│   └── DELIVERY_PLAN.md
├── supabase/
│   ├── config.toml                       # Supabase CLI local configuration (if using local CLI)
│   ├── migrations/
│   │   ├── 0001_core_schema.sql          # organisations, profiles, domains, purposes, datasets
│   │   ├── 0002_governance_schema.sql    # consents, requests, decisions, policy tables, audit_logs
│   │   ├── 0003_rls_and_helpers.sql      # SECURITY DEFINER helpers & RLS policies on all 11 tables
│   │   ├── 0004_policy_engine_rpc.sql    # evaluate_access_policy (cpbac-v1.0.0) & consent summary RPC
│   │   ├── 0005_workflow_rpcs.sql        # submit, withdraw, start_review, recommend, finalize, role RPCs
│   │   └── 0006_audit_triggers.sql       # dataset/consent audit triggers & audit_logs immutability guard
│   └── seed.sql                          # Synthetic org, domains, purposes, demo datasets & consents
├── src/
│   ├── assets/
│   │   └── main.css                      # @import "tailwindcss"; + clinical-governance @theme tokens
│   ├── lib/
│   │   ├── supabase.ts                   # Typed createClient(VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY)
│   │   └── formatters.ts                 # Date, duration, sensitivity, status, and action formatters
│   ├── types/
│   │   ├── database.ts                   # TypeScript interfaces matching PostgreSQL schema & RPC payloads
│   │   └── policy.ts                     # PolicyEvaluation, PolicyCondition, DecisionType types
│   ├── composables/
│   │   ├── useAuth.ts                    # Auth session, profile state, sign-in/up/out, role helpers
│   │   └── useToast.ts                   # Lightweight non-intrusive status notifications
│   ├── services/
│   │   ├── datasets.service.ts           # Dataset queries, admin CRUD, consent summary calls
│   │   ├── consents.service.ts           # Consent CRUD & withdrawal operations
│   │   ├── requests.service.ts           # Access request reads & submit/withdraw RPC wrappers
│   │   ├── governance.service.ts         # Review queue, recommendations, finalize & access_check RPCs
│   │   ├── audit.service.ts              # Paginated & filtered audit_logs queries
│   │   └── users.service.ts              # Org member listing & update_member_governance_role RPC
│   ├── components/
│   │   ├── ui/
│   │   │   ├── AppButton.vue
│   │   │   ├── StatusBadge.vue           # Semantic badges (status, sensitivity, ALLOW/DENY)
│   │   │   ├── DataTable.vue             # Clean accessible table with loading & empty states
│   │   │   ├── EmptyState.vue
│   │   │   ├── AlertBanner.vue
│   │   │   └── ConfirmModal.vue
│   │   ├── layout/
│   │   │   ├── AppShell.vue              # Sidebar + header + synthetic-data disclaimer banner
│   │   │   └── RoleNav.vue               # Role-aware navigation links
│   │   └── domain/
│   │       ├── PolicyEvaluationCard.vue  # Passed/failed condition breakdown + policy version badge
│   │       ├── DatasetFormModal.vue
│   │       ├── ConsentFormModal.vue
│   │       ├── WithdrawConsentModal.vue
│   │       └── AuditDetailDrawer.vue
│   ├── views/
│   │   ├── auth/
│   │   │   ├── LoginView.vue
│   │   │   └── RegisterView.vue
│   │   ├── shared/
│   │   │   └── ProfileView.vue
│   │   ├── researcher/
│   │   │   ├── ResearcherDashboardView.vue
│   │   │   ├── DatasetCatalogueView.vue
│   │   │   ├── DatasetDetailView.vue
│   │   │   ├── SubmitRequestView.vue
│   │   │   ├── MyRequestsView.vue
│   │   │   └── RequestDetailView.vue
│   │   └── governance/
│   │       ├── GovernanceDashboardView.vue
│   │       ├── ManageDatasetsView.vue
│   │       ├── ManageConsentsView.vue
│   │       ├── ReviewQueueView.vue
│   │       ├── ReviewRequestDetailView.vue
│   │       ├── AuditHistoryView.vue
│   │       └── ManageUsersView.vue
│   ├── router/
│   │   └── index.ts                      # Routes + auth/role navigation guards (UX only)
│   ├── App.vue
│   └── main.ts
├── tests/
│   ├── sql/
│   │   └── verify_rls_and_policy.sql     # Repeatable SQL assertions for RLS, immutability & CPBAC rules
│   └── unit/
│       └── formatters.spec.ts            # Lightweight Vitest checks for UI formatters & helpers
├── .env.example                          # VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY (no secret keys)
├── .gitignore
├── index.html
├── package.json
├── tsconfig.json
├── vite.config.ts
└── README.md
```

---

## 3. Detailed 10-Milestone Development Task Breakdown

Each milestone is independently buildable, verifiable, and leaves the application in a clean runnable state.

### Milestone 1 — Project Setup & Clinical Governance Design System
- **Goal:** Establish the Vue 3 + Vite + TypeScript + Tailwind CSS v4 + Vue Router foundation and reusable UI primitives.
- **Tasks:**
  1. Initialise Vite Vue-TS project, install `vue-router`, `@supabase/supabase-js`, `tailwindcss`, `@tailwindcss/vite`, and `lucide-vue-next` (clean clinical icons).
  2. Configure `@theme` design tokens in `src/assets/main.css` (slate surfaces, clinical teal `#0F766E` primary, semantic status colours, sans + monospace fonts).
  3. Build base accessible components: `AppButton`, `StatusBadge`, `EmptyState`, `AlertBanner`, `ConfirmModal`, `AppShell` (including persistent "Synthetic Demonstration Environment — Do Not Enter Real Patient Data" notice).
  4. Configure initial `router/index.ts` placeholder routes and `.env.example`.
- **Verification:** `npm run build` and `npm run dev` succeed with zero TypeScript or CSS warnings; base layout renders cleanly across desktop and mobile viewports.
- **Manual Config:** Copy `.env.example` to `.env` (Supabase keys populated in M2).

### Milestone 2 — Supabase Configuration, Core Schema & Synthetic Seed
- **Goal:** Provision the complete 11-table PostgreSQL schema, indexes, controlled vocabularies, and realistic synthetic seed data.
- **Tasks:**
  1. Write `0001_core_schema.sql` (`organisations`, `profiles`, `health_domains`, `research_purposes`, `datasets`) and `0002_governance_schema.sql` (`consent_records`, `access_requests`, `review_decisions`, `policy_versions`, `policy_evaluations`, `audit_logs`).
  2. Write `0003_rls_and_helpers.sql` (`SECURITY DEFINER` helpers, `on_auth_user_created` profile trigger, `profiles` privilege-protection trigger, and RLS policies on all 11 tables).
  3. Create `supabase/seed.sql` seeding:
     - 1 synthetic organisation (`Metro Community Health Trust`)
     - 3 health domains (`Mental Health`, `Maternal & Child Health`, `General Community Health`)
     - 7 controlled research purposes
     - Policy version `cpbac-v1.0.0`
     - 4 synthetic datasets across all 3 domains & sensitivity tiers + corresponding synthetic consent records (active, restricted, and expiring examples).
  4. Define matching TypeScript interfaces in `src/types/database.ts` and `src/types/policy.ts`, plus `src/lib/supabase.ts`.
- **Verification:** Migrations apply cleanly against PostgreSQL; Supabase Security/Performance Advisors report zero RLS-disabled tables and zero `auth_rls_initplan` warnings.
- **Manual Config:** User provides Supabase project URL & anon key in `.env` (or starts local Supabase CLI stack) and runs the migration scripts.

### Milestone 3 — Authentication, Profiles & Role-Based Workspaces
- **Goal:** Working registration, login, logout, profile editing, role-aware dashboards/navigation, and admin role management.
- **Tasks:**
  1. Implement `useAuth.ts` (session hydration, `onAuthStateChange`, profile fetch, role getters).
  2. Build `LoginView.vue`, `RegisterView.vue`, `ProfileView.vue`, and `RoleNav.vue`.
  3. Wire Vue Router auth & role guards (redirecting `researcher` to `/researcher` and `org_admin`/`governance_reviewer` to `/governance`).
  4. Add `update_member_governance_role` RPC + `ManageUsersView.vue` (`org_admin` only) to assign `governance_reviewer` and `can_final_approve`.
- **Verification:** Register a new account → verify DB assigns `researcher`; attempt direct client `supabase.from('profiles').update({ role: 'org_admin' })` → verify PostgreSQL rejects it; test admin promoting a user to `governance_reviewer`.
- **Manual Config:** Create/promote initial `org_admin` demo user via SQL snippet documented in `README.md` (since self-signup always defaults to `researcher`).

### Milestone 4 — Dataset Registry (Module B)
- **Goal:** Full admin dataset metadata management and researcher dataset catalogue.
- **Tasks:**
  1. Implement `datasets.service.ts` (CRUD, domain/purpose lookups, filtered queries).
  2. Build `ManageDatasetsView.vue` and `DatasetFormModal.vue` (`org_admin` CRUD, status transitions `draft`/`active`/`suspended`/`archived`, optional domain creation).
  3. Build `DatasetCatalogueView.vue` and `DatasetDetailView.vue` for researchers with search, domain filter, sensitivity filter, and purpose filter.
- **Verification:** Admin creates a `draft` dataset → confirm researcher cannot query it (even directly via Supabase client); admin activates it → researcher sees it immediately; researcher attempts `INSERT`/`UPDATE` on `datasets` → rejected by RLS.

### Milestone 5 — Consent Management (Module C)
- **Goal:** Full synthetic consent lifecycle management and safe consent summary exposure for researchers.
- **Tasks:**
  1. Implement `get_dataset_consent_summary` RPC in SQL and `consents.service.ts`.
  2. Build `ManageConsentsView.vue`, `ConsentFormModal.vue`, and `WithdrawConsentModal.vue` (requiring a withdrawal reason).
  3. Display read-only consent summary panel on `DatasetDetailView.vue` for researchers (showing active consent indicator, covered purposes, max duration, and ethics requirement—never internal notes).
- **Verification:** Admin creates active consent linked to a dataset, verifies researcher sees summary via RPC but receives zero rows if querying `consent_records` directly; admin withdraws a consent record and verifies `withdrawn_at` and `withdrawal_reason` persist.

### Milestone 6 — Research Access Requests (Module D)
- **Goal:** Researchers can submit structured access requests, track statuses, and withdraw pending requests.
- **Tasks:**
  1. Implement `submit_access_request` and `withdraw_access_request` RPCs (`0005_workflow_rpcs.sql`) and `requests.service.ts`.
  2. Build `SubmitRequestView.vue` (controlled purpose selector, justification, scope, duration, optional ethics ref, inline dataset constraint hints).
  3. Build `MyRequestsView.vue`, `ResearcherDashboardView.vue`, and `RequestDetailView.vue`.
- **Verification:** Researcher submits a request → appears in `pending`; researcher A cannot view researcher B's request; researcher cannot update `status` to `approved` via direct table update; researcher can withdraw own `pending` request.

### Milestone 7 — Consent-Aware Policy Evaluation Engine (`cpbac-v1.0.0`)
- **Goal:** Build and verify the core technical contribution—deterministic server-side policy evaluation with structured condition explanations.
- **Tasks:**
  1. Implement `0004_policy_engine_rpc.sql` (`evaluate_access_policy` enforcing `C1`–`C9`, persisting immutable `policy_evaluations` snapshots).
  2. Wire automatic `pre_check` evaluation inside `submit_access_request`.
  3. Build reusable `PolicyEvaluationCard.vue` displaying Decision badge (`ALLOW`/`DENY`), `policy_version`, summary reason, passed conditions checklist, and failed conditions alerts.
  4. Embed `PolicyEvaluationCard.vue` on `RequestDetailView.vue` and governance review pages.
- **Verification:** Execute test cases covering all 9 rules: purpose mismatch (`C4`/`C6`), no active consent (`C5`), withdrawn consent (`C5`), excessive duration (`C7`), missing ethics ref on high-sensitivity dataset (`C8`), and compliant request (all pass).

### Milestone 8 — Review, Approval Workflow & Live Access Check (Module E)
- **Goal:** Complete reviewer recommendations, policy-gated approvals/rejections/revocations, and simulated live access verification.
- **Tasks:**
  1. Complete `start_request_review`, `record_review_recommendation`, and `finalize_access_request` RPCs in `0005_workflow_rpcs.sql` and `governance.service.ts`.
  2. Build `GovernanceDashboardView.vue`, `ReviewQueueView.vue`, and `ReviewRequestDetailView.vue` (split layout: request + linked consents on left, live Policy Evaluation Inspector + recommendation/decision actions on right).
  3. Add **Simulated Access Check** (`evaluate_access_policy(id, 'access_check')`) button on `RequestDetailView.vue` and `ReviewRequestDetailView.vue`.
- **Verification:**
  - Reviewer with `can_final_approve = false` submits recommendation → succeeds; attempts `finalize_access_request` → blocked server-side.
  - Admin attempts to approve a purpose-mismatch request → blocked by `approval_gate` (`applied: false`), status remains unchanged, evaluation logged.
  - Admin approves compliant request → Simulated Access Check returns `ALLOW`.
  - Admin withdraws linked consent → Simulated Access Check immediately returns `DENY` citing `C5_CONSENT_ACTIVE`.

### Milestone 9 — Immutable Audit History (Module F)
- **Goal:** Complete tamper-resistant audit trail across every governance and access action plus an Audit Explorer UI.
- **Tasks:**
  1. Finalise `0006_audit_triggers.sql`: automatic triggers on `datasets` and `consent_records`, audit writes across all workflow/policy RPCs, `REVOKE UPDATE, DELETE ON public.audit_logs FROM authenticated, anon`, and `BEFORE UPDATE OR DELETE` immutability trigger.
  2. Implement `audit.service.ts` (paginated, filterable by action, entity type, date range).
  3. Build `AuditHistoryView.vue` and `AuditDetailDrawer.vue` (clean formatted metadata + collapsible JSON detail).
- **Verification:** Perform end-to-end journey (create dataset → add consent → submit request → recommend → approve → verify access ALLOW → withdraw consent → verify access DENY) and confirm every step appears chronologically; verify `UPDATE` and `DELETE` on `audit_logs` fail for every role.

### Milestone 10 — Verification Suite, Security Hardening & Deployment Docs
- **Goal:** Validate security boundaries, verify all acceptance criteria, and document local setup and cloud deployment.
- **Tasks:**
  1. Write repeatable `tests/sql/verify_rls_and_policy.sql` testing RLS isolation, privilege-escalation blocks, immutability, and all `cpbac-v1.0.0` pass/fail branches.
  2. Add unit tests for UI formatters/helpers (`tests/unit/formatters.spec.ts`) and run `npm run build` + type-check (`vue-tsc --noEmit`).
  3. Run Supabase Security & Performance Advisors and resolve any warnings.
  4. Write comprehensive `README.md` covering local setup, synthetic demo walkthrough script (for stakeholder demonstrations), Vercel/Netlify frontend deployment steps, Supabase hosted setup, and explicit security/compliance limitations.
- **Verification:** All 9 Acceptance Criteria in [PRD.md](PRD.md#19-acceptance-criteria-mvp-release-definition-of-done) pass with observed outputs recorded.

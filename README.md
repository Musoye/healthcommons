# HealthCommons

**An Open-Source Framework for Community-Governed Health Data Access and Responsible Data Reuse**

HealthCommons is a focused, open-source health data governance MVP built with **Vue 3**, **TypeScript**, **Tailwind CSS v4**, and **Supabase (PostgreSQL, Auth, Row Level Security, and PL/pgSQL RPCs)**.

Rather than storing clinical records or acting as an enterprise data warehouse, HealthCommons operates as a **metadata-only governance and policy control plane** demonstrating **Consent-Aware, Purpose-Bound Access Control (`cpbac-v1.0.0`)**.

> **Synthetic Demonstration Policy:** HealthCommons MVP is designed strictly for **synthetic dataset metadata and synthetic consent records**. Never enter real patient records, Protected Health Information (PHI), or Personally Identifiable Information (PII).

---

## Architecture & Planning Documentation

- **[Technical Architecture & Database Specification](docs/ARCHITECTURE_AND_SCHEMA.md)** — Mermaid architecture diagram, ERD, 11-table PostgreSQL schema specification, RLS/RPC security matrix, and state machine.
- **[Delivery Plan & Folder Structure](docs/DELIVERY_PLAN.md)** — Feature prioritisation matrix, repository structure, and 10-milestone breakdown.
- **[Supabase Setup Guide](supabase/README.md)** — Step-by-step instructions for hosted Supabase SQL Editor and local Supabase CLI.

---

## Core Capabilities (MVP Modules A–F)

1. **Authentication & Role Workspaces (Module A):** Email/password auth, automatic least-privilege `researcher` onboarding via database trigger, profile editing, separate Researcher and Governance workspaces, and `org_admin` role/authority management (`update_member_governance_role` RPC).
2. **Multi-Domain Dataset Registry (Module B):** Metadata-only dataset stewardship across configurable health domains (seeded with Maternal & Child Health, Mental Health, and General Community Health), sensitivity tiers (`low`, `moderate`, `high`, `restricted`), controlled research purposes, and lifecycle statuses (`draft`, `active`, `suspended`, `archived`).
3. **Synthetic Consent Management (Module C):** Dataset-linked synthetic consent agreements specifying permitted/prohibited purposes, duration caps, ethics approval requirements, validity dates, audited withdrawal recording, and a safe `get_dataset_consent_summary` RPC for researchers.
4. **Research Access Requests (Module D):** Structured request intake specifying controlled intended purpose, justification, requested data scope, duration, and ethics approval reference; status tracking; and pending-request withdrawal.
5. **Review, Approval & Consent-Aware Policy Engine (`cpbac-v1.0.0`, Module E):**
   - Server-side `evaluate_access_policy` PostgreSQL RPC evaluating 9 deterministic rules (`C1_ROLE_ELIGIBLE` through `C9_GOVERNANCE_APPROVAL`) and returning `ALLOW`/`DENY`, reason, `passed_conditions`, `failed_conditions`, and `policy_version`.
   - Governance Review Queue, reviewer recommendations, policy-gated final approvals (blocking non-compliant approvals while preserving audit snapshots), and a **Simulated Access Check** demonstrating immediate `DENY` after mid-study consent withdrawal.
6. **Immutable Audit History (Module F):** Append-only `audit_logs` ledger populated exclusively by PostgreSQL triggers and `SECURITY DEFINER` RPCs, protected by RLS, revoked DML privileges, and a `BEFORE UPDATE OR DELETE` immutability trigger.

---

## Local Development Setup

### Prerequisites
- **Node.js 22+** (tested on Node `v22.12.0` / npm `10.9.0`)
- A **Supabase** project (free hosted tier at https://supabase.com/dashboard, or local Supabase CLI + Docker)

### 1. Install Frontend Dependencies
*(On Windows PowerShell where script execution policy blocks `npm.ps1`, use `npm.cmd`.)*

```powershell
npm.cmd install
```

### 2. Provision the Supabase Database
Run the migrations in exact order inside your Supabase **SQL Editor** (or via `supabase db reset` if using local CLI):

1. `supabase/migrations/0001_core_schema.sql`
2. `supabase/migrations/0002_governance_schema.sql`
3. `supabase/migrations/0003_rls_and_helpers.sql`
4. `supabase/migrations/0004_role_management_rpc.sql`
5. `supabase/migrations/0005_consent_summary_rpc.sql`
6. `supabase/migrations/0006_access_request_rpcs.sql`
7. `supabase/migrations/0007_policy_engine_rpc.sql`
8. `supabase/migrations/0008_governance_review_rpcs.sql`
9. `supabase/migrations/0009_audit_triggers.sql`
10. `supabase/seed.sql`

### 3. Configure Environment Variables
Copy `.env.example` to `.env` and populate your **public** Supabase values from **Project Settings → API Keys** (or the **Connect** dialog):

```env
VITE_SUPABASE_URL=https://your-project-ref.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_your-key-here
```

*(Legacy `VITE_SUPABASE_ANON_KEY` is also automatically supported as a fallback if your project uses legacy JWT keys.)*

> **Security Rule:** Never place a Supabase Secret key (`sb_secret_...`) or legacy `service_role` key in `.env` or frontend code. `src/lib/supabase.ts` actively rejects both if accidentally configured.

### 4. Start the Local Dev Server

```powershell
npm.cmd run dev
```

### 5. Create Demo Accounts (Researcher, Reviewer, Admin)
1. Register accounts on `/register` (for example, `admin@demo.org`, `reviewer@demo.org`, and `researcher@demo.org`). Every self-registered account starts as `researcher`.
2. Promote your first Organisation Administrator once in the Supabase **SQL Editor**:
   ```sql
   UPDATE public.profiles
      SET role = 'org_admin',
          can_final_approve = true
    WHERE email = 'admin@demo.org';
   ```
3. Sign in as `admin@demo.org`, open **Team & Roles (`/governance/users`)**, and promote `reviewer@demo.org` to **Governance Reviewer** (optionally toggling final approval authority).

---

## Stakeholder Demonstration Script

1. **Purpose-Mismatch Enforcement:** Sign in as `researcher@demo.org` → open *Synthetic Maternal Care Outcomes 2025* → submit a request with intended purpose `commercial_product_dev`. Observe the automatic `pre_check` flagging `DENY` (`C4_PURPOSE_ALLOWED`, `C6_CONSENT_PURPOSE`). Sign in as `admin@demo.org` → attempt to click **Approve Request** → observe PostgreSQL blocking approval (`blocked_by_policy: true`) while recording the failed check in Audit History.
2. **Compliant Request & Governance Review:** As `researcher@demo.org`, submit a second request for *Synthetic Maternal Care Outcomes 2025* with `maternal_health`, duration `90` days, and IRB reference `IRB-2026-042`. As `reviewer@demo.org` (recommendation-only), submit `recommend_approve`. As `admin@demo.org`, approve the request.
3. **Live Access Verification (`ALLOW`):** Click **Run Simulated Access Check** → `cpbac-v1.0.0` returns **`ALLOW`** across all 9 rules and logs `access.allowed`.
4. **Dynamic Consent Withdrawal (`DENY`):** As `admin@demo.org`, navigate to **Consent Records**, open `CONSENT-MCH-2026-001`, and click **Withdraw** with a reason. Return to the approved request and click **Run Simulated Access Check** again → `cpbac-v1.0.0` immediately returns **`DENY`** citing `C5_CONSENT_ACTIVE` and logs `access.denied`.
5. **Immutable Audit Trail:** Open **Audit History (`/governance/audit`)** to inspect the complete chronological chain of dataset, consent, request, review, policy, and access events with expandable JSON snapshots.

---

## Automated Verification & Testing

### Frontend Type-Check, Unit Tests & Production Build
```powershell
npm.cmd run type-check
npm.cmd run test
npm.cmd run build
```

The Vitest suite covers:
- SQL migration security invariants (RLS enabled on all 11 tables, locked `search_path`, `audit_logs` immutability, RPC role guards)
- `cpbac-v1.0.0` policy rule logic (`C1`–`C9`)
- Comparative evaluation harness (`RBAC` vs. `Basic ABAC` vs. `CPBAC v1.0.0`)
- Supabase frontend env secret-key guard
- Route access guards, dataset/consent/request/audit filter helpers, and formatters

### Live PostgreSQL RLS & Policy Verification Script
Paste [tests/sql/verify_rls_and_policy.sql](tests/sql/verify_rls_and_policy.sql) into the Supabase SQL Editor (after applying `0001`–`0009` and `seed.sql`). It executes 8 live security assertions under `SET LOCAL ROLE authenticated` (role-escalation block, draft-dataset isolation, raw-consent isolation, purpose-mismatch approval block, reviewer authority check, dynamic consent withdrawal `ALLOW` → `DENY`, and `audit_logs` immutability) and finishes with `ROLLBACK;` so no test rows remain.

---

## Cloud Deployment (Cloudflare Pages / Vercel / Netlify + Supabase)

1. **Backend:** Keep your hosted Supabase project with migrations `0001`–`0009` applied and verify 0 warnings in **Supabase Dashboard → Advisors (Security & Performance)**.
2. **Frontend (Cloudflare Pages):** Connect the repository under **Workers & Pages → Pages**, set build command `npm run build`, output directory `dist` (uses `public/_redirects` for SPA routing), and set `NODE_VERSION=22`, `VITE_SUPABASE_URL`, and `VITE_SUPABASE_PUBLISHABLE_KEY` (or `VITE_SUPABASE_ANON_KEY`).
3. **Frontend (Vercel):** Connect the repository to Vercel (uses `vercel.json` for SPA route rewrites), set build command `npm run build`, output directory `dist`, and configure `VITE_SUPABASE_URL` + `VITE_SUPABASE_PUBLISHABLE_KEY` (or `VITE_SUPABASE_ANON_KEY`).
4. **Frontend (Netlify):** Connect the repository to Netlify (uses `public/_redirects` for SPA route rewrites), set build command `npm run build`, publish directory `dist`, and configure the same two public `VITE_` variables.

---

## Security Boundaries & Demonstration Limitations

- **Not Certified for Clinical Production:** HealthCommons MVP has **not** undergone HIPAA, GDPR, UK GDPR, NDPR, or ISO 27001 certification and must never store real patient data.
- **Simulated Data Access:** The MVP demonstrates live policy decision enforcement via `evaluate_access_policy(..., 'access_check')` rather than streaming real clinical data files.
- **Database Owner Boundary:** PostgreSQL superusers / Supabase project owners can bypass table triggers; tamper-evident cryptographic hash chaining or WORM archival is deferred to post-MVP work.
- **Single-Organisation Default Binding:** Self-registration binds to one seeded default organisation in MVP; multi-organisation onboarding is deferred to Phase 2 while all tables already include `organisation_id`.
- **Research Claim Caution:** No novelty claim is made for consent-aware, purpose-bound access control prior to formal literature review; the codebase serves as a reproducible foundation for comparative evaluation.

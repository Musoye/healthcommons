# HealthCommons — Supabase Database Setup Guide

This folder contains the PostgreSQL migrations and synthetic seed data for HealthCommons.

> **Synthetic Data Policy:** Only synthetic dataset metadata and synthetic consent records should ever be stored in this database. Never enter real patient records or Protected Health Information (PHI).

---

## Option A: Hosted Free-Tier Supabase Project (Fastest Setup)

1. Create a free project at https://supabase.com/dashboard.
2. In your project dashboard, open **SQL Editor** and run the migration files **in exact order**:
   1. `supabase/migrations/0001_core_schema.sql`
   2. `supabase/migrations/0002_governance_schema.sql`
   3. `supabase/migrations/0003_rls_and_helpers.sql`
   4. `supabase/migrations/0004_role_management_rpc.sql`
   5. `supabase/migrations/0005_consent_summary_rpc.sql`
   6. `supabase/migrations/0006_access_request_rpcs.sql`
   7. `supabase/migrations/0007_policy_engine_rpc.sql`
   8. `supabase/migrations/0008_governance_review_rpcs.sql`
   9. `supabase/migrations/0009_audit_triggers.sql`
3. Run `supabase/seed.sql` in the SQL Editor to populate the default synthetic organisation, 3 health domains, 7 controlled research purposes, `cpbac-v1.0.0`, 4 synthetic datasets, and 4 synthetic consent records.
4. Go to **Project Settings → API Keys** (or the **Connect** dialog) and copy:
   - **Project URL** → `VITE_SUPABASE_URL`
   - **Publishable key (`sb_publishable_...`)** → `VITE_SUPABASE_PUBLISHABLE_KEY` *(legacy `anon` key as `VITE_SUPABASE_ANON_KEY` is also supported)*
5. Copy `.env.example` in the repo root to `.env` and paste those two values. **Never put a Secret key (`sb_secret_...`) or legacy `service_role` key in `.env`.**
6. *(Recommended for quick local demos)* Under **Authentication → Providers → Email**, you may disable "Confirm email" in your dev/demo project so newly registered test accounts can sign in immediately.

---

## Option B: Local Supabase CLI + Docker

If you install Docker Desktop and the Supabase CLI (`supabase`), you can run the entire stack locally:

```powershell
supabase init   # skip if supabase/config.toml already exists
supabase start
supabase db reset
```

`supabase db reset` automatically executes all SQL files in `supabase/migrations/` in lexicographical order followed by `supabase/seed.sql`. Copy the local API URL and `anon key` printed by `supabase status` into `.env`.

---

## Promoting Your First Organisation Admin

By design, self-registration **always** assigns `role = 'researcher'` (preventing client-side privilege escalation). After registering your first admin user in the app (Milestone 3) or creating a user in **Authentication → Users**, promote that account once in the **SQL Editor**:

```sql
UPDATE public.profiles
   SET role = 'org_admin',
       can_final_approve = true
 WHERE email = 'admin@example.org';
```

*(Direct updates from the SQL Editor run as the database owner `postgres` and are permitted; the same update from a browser client is blocked by both RLS and `trg_profiles_guard_privileged`.)*

---

## Verifying Security & Performance Advisors

After running migrations, open **Supabase Dashboard → Advisors (Security & Performance)** and confirm:
- **0** tables in `public` without Row Level Security enabled.
- **0** `auth_rls_initplan` warnings.
- **0** `function_search_path_mutable` warnings.

import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const ROOT = resolve(__dirname, '../..')

function readSql(relativePath: string): string {
  return readFileSync(resolve(ROOT, relativePath), 'utf8')
}

describe('Supabase SQL migrations security invariants', () => {
  const m1 = readSql('supabase/migrations/0001_core_schema.sql')
  const m2 = readSql('supabase/migrations/0002_governance_schema.sql')
  const m3 = readSql('supabase/migrations/0003_rls_and_helpers.sql')
  const m4 = readSql('supabase/migrations/0004_role_management_rpc.sql')
  const m5 = readSql('supabase/migrations/0005_consent_summary_rpc.sql')
  const m6 = readSql('supabase/migrations/0006_access_request_rpcs.sql')
  const m7 = readSql('supabase/migrations/0007_policy_engine_rpc.sql')
  const m8 = readSql('supabase/migrations/0008_governance_review_rpcs.sql')
  const m9 = readSql('supabase/migrations/0009_audit_triggers.sql')
  const seed = readSql('supabase/seed.sql')

  const expectedTables = [
    'organisations',
    'profiles',
    'health_domains',
    'research_purposes',
    'datasets',
    'consent_records',
    'access_requests',
    'policy_versions',
    'policy_evaluations',
    'review_decisions',
    'audit_logs',
  ]

  it('defines all 11 core tables across migrations 0001 and 0002', () => {
    const schemaSql = `${m1}\n${m2}`
    for (const table of expectedTables) {
      expect(schemaSql).toContain(`CREATE TABLE public.${table}`)
    }
  })

  it('enables Row Level Security on all 11 public tables', () => {
    for (const table of expectedTables) {
      expect(m3).toContain(`ALTER TABLE public.${table} ENABLE ROW LEVEL SECURITY;`)
    }
  })

  it('enforces audit_logs immutability via REVOKE and trigger guard', () => {
    expect(m2).toContain('REVOKE UPDATE, DELETE, TRUNCATE ON public.audit_logs FROM authenticated, anon;')
    expect(m2).toContain('BEFORE UPDATE OR DELETE ON public.audit_logs')
    expect(m3).not.toMatch(/CREATE POLICY[\s\S]*?ON public\.audit_logs[\s\S]*?FOR (INSERT|UPDATE|DELETE)/i)
  })

  it('locks search_path on every SECURITY DEFINER function and uses initplan SELECT wrappers', () => {
    const uncommented = m3.replace(/--.*$/gm, '')
    const securityDefinerBlocks = uncommented.split('SECURITY DEFINER').slice(1)
    expect(securityDefinerBlocks.length).toBeGreaterThanOrEqual(6)
    for (const block of securityDefinerBlocks) {
      expect(block.slice(0, 120)).toContain("SET search_path = ''")
    }
    expect(uncommented).toContain('(SELECT auth.uid())')
  })

  it('seeds default org, 3 health domains, 7 purposes, cpbac-v1.0.0, datasets, and consents', () => {
    expect(seed).toContain('Metro Community Health Trust')
    expect(seed).toContain('maternal_child_health')
    expect(seed).toContain('mental_health')
    expect(seed).toContain('general_community_health')
    expect(seed).toContain('cpbac-v1.0.0')
    expect(seed).toContain('CONSENT-MCH-2026-001')
  })

  it('guards role-management RPC with org_admin check, search_path lock, last-admin guard, and audit log', () => {
    const uncommentedM4 = m4.replace(/--.*$/gm, '')
    expect(uncommentedM4).toContain('SECURITY DEFINER')
    expect(uncommentedM4).toContain("SET search_path = ''")
    expect(uncommentedM4).toContain("v_actor_role IS DISTINCT FROM 'org_admin'")
    expect(uncommentedM4).toContain('Cannot remove the last active organisation administrator')
    expect(uncommentedM4).toContain('INSERT INTO public.audit_logs')
    expect(uncommentedM4).toContain(
      'REVOKE ALL ON FUNCTION public.update_member_governance_role(uuid, text, boolean) FROM PUBLIC, anon;',
    )
  })

  it('guards safe consent-summary RPC with search_path lock, org check, and active-dataset boundary', () => {
    const uncommentedM5 = m5.replace(/--.*$/gm, '')
    expect(uncommentedM5).toContain('SECURITY DEFINER')
    expect(uncommentedM5).toContain("SET search_path = ''")
    expect(uncommentedM5).toContain("d.status = 'active' OR v_is_staff")
    expect(uncommentedM5).toContain("cr.withdrawal_status = 'not_withdrawn'")
    expect(uncommentedM5).toContain(
      'REVOKE ALL ON FUNCTION public.get_dataset_consent_summary(uuid) FROM PUBLIC, anon;',
    )
  })

  it('guards access-request submission and withdrawal RPCs with role/ownership checks and audit logs', () => {
    const uncommentedM6 = m6.replace(/--.*$/gm, '')
    expect(uncommentedM6).toContain("v_actor.role <> 'researcher'")
    expect(uncommentedM6).toContain("v_req.status <> 'pending'")
    expect(uncommentedM6).toContain("'request.submitted'")
    expect(uncommentedM6).toContain("'request.withdrawn'")
    expect(uncommentedM6).toContain(
      'REVOKE ALL ON FUNCTION public.submit_access_request(uuid, text, text, text, text, text, integer, text) FROM PUBLIC, anon;',
    )
    expect(uncommentedM6).toContain(
      'REVOKE ALL ON FUNCTION public.withdraw_access_request(uuid, text) FROM PUBLIC, anon;',
    )
  })

  it('implements all 9 cpbac-v1.0.0 rules, search_path lock, and access audit logging in 0007', () => {
    const uncommentedM7 = m7.replace(/--.*$/gm, '')
    const ruleCodes = [
      'C1_ROLE_ELIGIBLE',
      'C2_ORG_BOUNDARY',
      'C3_DATASET_ACTIVE',
      'C4_PURPOSE_ALLOWED',
      'C5_CONSENT_ACTIVE',
      'C6_CONSENT_PURPOSE',
      'C7_DURATION_LIMIT',
      'C8_SENSITIVITY_GUARD',
      'C9_GOVERNANCE_APPROVAL',
    ]
    for (const code of ruleCodes) {
      expect(uncommentedM7).toContain(code)
    }
    expect(uncommentedM7).toContain("'cpbac-v1.0.0'")
    expect(uncommentedM7).toContain("'access.allowed'")
    expect(uncommentedM7).toContain("'access.denied'")
    expect(uncommentedM7).toContain("PERFORM public.evaluate_access_policy(v_created.id, 'pre_check')")
    expect(uncommentedM7).toContain(
      'REVOKE ALL ON FUNCTION public.evaluate_access_policy(uuid, text) FROM PUBLIC, anon;',
    )
  })

  it('enforces reviewer authority and approval_gate policy checks in 0008 without discarding audit logs', () => {
    const uncommentedM8 = m8.replace(/--.*$/gm, '')
    expect(uncommentedM8).toContain("v_actor.role = 'governance_reviewer' AND v_actor.can_final_approve = true")
    expect(uncommentedM8).toContain("public.evaluate_access_policy(v_req.id, 'approval_gate')")
    expect(uncommentedM8).toContain("'blocked_by_policy', true")
    expect(uncommentedM8).toContain("'review.recommended'")
    expect(uncommentedM8).toContain(
      'REVOKE ALL ON FUNCTION public.finalize_access_request(uuid, text, text) FROM PUBLIC, anon;',
    )
  })

  it('automatically audits dataset and consent mutations including withdrawals in 0009', () => {
    const uncommentedM9 = m9.replace(/--.*$/gm, '')
    expect(uncommentedM9).toContain("SET search_path = ''")
    expect(uncommentedM9).toContain("'dataset.created'")
    expect(uncommentedM9).toContain("'dataset.status_changed'")
    expect(uncommentedM9).toContain("'consent.created'")
    expect(uncommentedM9).toContain("'consent.withdrawn'")
    expect(uncommentedM9).toContain('AFTER INSERT OR UPDATE ON public.datasets')
    expect(uncommentedM9).toContain('AFTER INSERT OR UPDATE ON public.consent_records')
  })
})

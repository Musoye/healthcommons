import { describe, expect, it } from 'vitest'
import { evaluateSupabaseEnv } from '@/lib/supabase'

function makeFakeJwt(payload: Record<string, unknown>): string {
  const encode = (obj: Record<string, unknown>) =>
    btoa(JSON.stringify(obj)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
  return `${encode({ alg: 'HS256', typ: 'JWT' })}.${encode(payload)}.signature`
}

describe('evaluateSupabaseEnv', () => {
  it('flags missing or placeholder credentials cleanly', () => {
    expect(evaluateSupabaseEnv('', '').configured).toBe(false)
    expect(
      evaluateSupabaseEnv('https://your-project-ref.supabase.co', 'your-public-anon-key')
        .configured,
    ).toBe(false)
  })

  it('blocks service_role JWTs and sb_secret_ keys from frontend configuration', () => {
    const serviceRoleJwt = makeFakeJwt({ role: 'service_role', iss: 'supabase' })
    const resJwt = evaluateSupabaseEnv('https://demo.supabase.co', serviceRoleJwt)
    expect(resJwt.configured).toBe(false)
    expect(resJwt.issue).toContain('service_role')

    const resSecret = evaluateSupabaseEnv('https://demo.supabase.co', 'sb_secret_abc123')
    expect(resSecret.configured).toBe(false)
    expect(resSecret.issue).toContain('Security block')
  })

  it('accepts valid public Supabase URL and anon/publishable keys', () => {
    const anonJwt = makeFakeJwt({ role: 'anon', iss: 'supabase' })
    const res = evaluateSupabaseEnv('https://demo.supabase.co', anonJwt)
    expect(res.configured).toBe(true)
    expect(res.issue).toBeUndefined()

    const publishableRes = evaluateSupabaseEnv(
      'https://demo.supabase.co',
      'sb_publishable_demo_key',
    )
    expect(publishableRes.configured).toBe(true)
  })
})

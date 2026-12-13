import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/types/database'

export interface SupabaseEnvCheck {
  configured: boolean
  url: string
  anonKey: string
  issue?: string
}

const PLACEHOLDER_URL = 'https://your-project-ref.supabase.co'
const PLACEHOLDER_KEY = 'your-public-anon-key'

/**
 * Validates public Supabase environment variables without throwing during
 * unconfigured local previews. Rejects accidental service_role JWTs.
 */
export function evaluateSupabaseEnv(rawUrl?: string, rawAnonKey?: string): SupabaseEnvCheck {
  const url = (rawUrl ?? '').trim()
  const anonKey = (rawAnonKey ?? '').trim()

  if (!url || !anonKey || url === PLACEHOLDER_URL || anonKey === PLACEHOLDER_KEY) {
    return {
      configured: false,
      url,
      anonKey,
      issue:
        'Supabase environment variables are not configured yet. Copy .env.example to .env and add VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.',
    }
  }

  // Basic guard: reject accidental Supabase service_role keys in frontend env
  if (anonKey.startsWith('sb_secret_') || isServiceRoleJwt(anonKey)) {
    return {
      configured: false,
      url,
      anonKey: '',
      issue:
        'Security block: a Supabase secret/service_role key was detected in VITE_SUPABASE_ANON_KEY. Only the public anon/publishable key is permitted in frontend code.',
    }
  }

  return {
    configured: true,
    url,
    anonKey,
  }
}

function isServiceRoleJwt(token: string): boolean {
  const parts = token.split('.')
  if (parts.length !== 3) return false
  try {
    const payloadJson = atob(parts[1].replace(/-/g, '+').replace(/_/g, '/'))
    const payload = JSON.parse(payloadJson) as { role?: string }
    return payload.role === 'service_role'
  } catch {
    return false
  }
}

export const supabaseEnv = evaluateSupabaseEnv(
  import.meta.env.VITE_SUPABASE_URL,
  import.meta.env.VITE_SUPABASE_ANON_KEY,
)

export const isSupabaseConfigured = supabaseEnv.configured

export const supabase: SupabaseClient<Database> | null = supabaseEnv.configured
  ? createClient<Database>(supabaseEnv.url, supabaseEnv.anonKey, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true,
      },
    })
  : null

export function requireSupabase(): SupabaseClient<Database> {
  if (!supabase) {
    throw new Error(
      supabaseEnv.issue ??
        'Supabase client is not configured. Check VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in .env.',
    )
  }
  return supabase
}

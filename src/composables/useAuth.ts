import { computed, ref } from 'vue'
import type { Session, User } from '@supabase/supabase-js'
import { isSupabaseConfigured, requireSupabase, supabase, supabaseEnv } from '@/lib/supabase'
import { getDefaultHomeRoute } from '@/lib/routeGuards'
import type { OrganisationRow, ProfileRow } from '@/types/database'
import type { UserRole } from '@/types/ui'

const session = ref<Session | null>(null)
const user = ref<User | null>(null)
const profile = ref<ProfileRow | null>(null)
const organisation = ref<OrganisationRow | null>(null)
const loading = ref(false)
const initialized = ref(false)
const authError = ref<string | null>(null)

let initPromise: Promise<void> | null = null
let authListenerBound = false

async function loadUserProfile(userId: string): Promise<void> {
  if (!supabase) return

  const { data: profileData, error: profileErr } = await supabase
    .from('profiles')
    .select('*')
    .eq('id', userId)
    .single()

  if (profileErr || !profileData) {
    profile.value = null
    organisation.value = null
    authError.value =
      profileErr?.message ?? 'Unable to load your profile record. Confirm database migrations ran.'
    return
  }

  profile.value = profileData as ProfileRow

  const { data: orgData, error: orgErr } = await supabase
    .from('organisations')
    .select('*')
    .eq('id', profile.value.organisation_id)
    .single()

  if (orgErr) {
    organisation.value = null
  } else {
    organisation.value = orgData as OrganisationRow
  }
}

function clearAuthState() {
  session.value = null
  user.value = null
  profile.value = null
  organisation.value = null
}

async function initAuth(): Promise<void> {
  if (initialized.value) return
  if (initPromise) return initPromise

  initPromise = (async () => {
    loading.value = true
    authError.value = null

    if (!isSupabaseConfigured || !supabase) {
      initialized.value = true
      loading.value = false
      return
    }

    try {
      const { data, error } = await supabase.auth.getSession()
      if (error) {
        authError.value = error.message
        clearAuthState()
      } else if (data.session?.user) {
        session.value = data.session
        user.value = data.session.user
        await loadUserProfile(data.session.user.id)
      } else {
        clearAuthState()
      }

      if (!authListenerBound) {
        authListenerBound = true
        supabase.auth.onAuthStateChange((_event, nextSession) => {
          session.value = nextSession
          user.value = nextSession?.user ?? null

          if (nextSession?.user) {
            void loadUserProfile(nextSession.user.id)
          } else {
            profile.value = null
            organisation.value = null
          }
        })
      }
    } finally {
      initialized.value = true
      loading.value = false
    }
  })()

  return initPromise
}

async function signIn(email: string, password: string): Promise<{ error: string | null }> {
  if (!isSupabaseConfigured || !supabase) {
    return { error: supabaseEnv.issue ?? 'Supabase is not configured.' }
  }

  authError.value = null
  const { data, error } = await supabase.auth.signInWithPassword({
    email: email.trim(),
    password,
  })

  if (error) {
    return { error: error.message }
  }

  session.value = data.session
  user.value = data.user
  if (data.user) {
    await loadUserProfile(data.user.id)
  }

  return { error: authError.value }
}

async function signUp(payload: {
  email: string
  password: string
  fullName: string
  affiliation?: string
}): Promise<{ error: string | null; requiresEmailConfirmation: boolean }> {
  if (!isSupabaseConfigured || !supabase) {
    return {
      error: supabaseEnv.issue ?? 'Supabase is not configured.',
      requiresEmailConfirmation: false,
    }
  }

  authError.value = null

  // Note: Only non-privileged display metadata is sent. Role is strictly assigned
  // server-side as 'researcher' by the handle_new_user() PostgreSQL trigger.
  const { data, error } = await supabase.auth.signUp({
    email: payload.email.trim(),
    password: payload.password,
    options: {
      data: {
        full_name: payload.fullName.trim(),
        affiliation: payload.affiliation?.trim() || null,
      },
    },
  })

  if (error) {
    return { error: error.message, requiresEmailConfirmation: false }
  }

  if (data.session?.user) {
    session.value = data.session
    user.value = data.session.user
    await loadUserProfile(data.session.user.id)
    return { error: authError.value, requiresEmailConfirmation: false }
  }

  return { error: null, requiresEmailConfirmation: true }
}

async function signOut(): Promise<void> {
  if (supabase) {
    await supabase.auth.signOut()
  }
  clearAuthState()
}

async function updateOwnProfile(updates: {
  full_name: string
  affiliation: string | null
  job_title: string | null
}): Promise<{ error: string | null }> {
  if (!user.value) {
    return { error: 'You must be signed in to update your profile.' }
  }

  const client = requireSupabase()
  const { data, error } = await client
    .from('profiles')
    .update({
      full_name: updates.full_name.trim(),
      affiliation: updates.affiliation?.trim() || null,
      job_title: updates.job_title?.trim() || null,
    })
    .eq('id', user.value.id)
    .select('*')
    .single()

  if (error) {
    return { error: error.message }
  }

  profile.value = data as ProfileRow
  return { error: null }
}

async function refreshProfile(): Promise<void> {
  if (user.value) {
    await loadUserProfile(user.value.id)
  }
}

export function useAuth() {
  const isAuthenticated = computed(() => Boolean(session.value && user.value && profile.value))
  const role = computed<UserRole | null>(() => profile.value?.role ?? null)
  const isOrgAdmin = computed(() => role.value === 'org_admin')
  const isGovernanceReviewer = computed(() => role.value === 'governance_reviewer')
  const isGovernanceStaff = computed(
    () => role.value === 'org_admin' || role.value === 'governance_reviewer',
  )
  const isResearcher = computed(() => role.value === 'researcher')
  const canFinalApprove = computed(
    () =>
      Boolean(
        profile.value &&
          profile.value.account_status === 'active' &&
          (profile.value.role === 'org_admin' ||
            (profile.value.role === 'governance_reviewer' && profile.value.can_final_approve)),
      ),
  )
  const defaultHomeRoute = computed(() => getDefaultHomeRoute(role.value))

  return {
    session,
    user,
    profile,
    organisation,
    loading,
    initialized,
    authError,
    isAuthenticated,
    role,
    isOrgAdmin,
    isGovernanceReviewer,
    isGovernanceStaff,
    isResearcher,
    canFinalApprove,
    defaultHomeRoute,
    initAuth,
    signIn,
    signUp,
    signOut,
    updateOwnProfile,
    refreshProfile,
  }
}

<script setup lang="ts">
import { ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Building2, LogOut, ShieldCheck } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { formatDate, formatRole } from '@/lib/formatters'

const router = useRouter()
const { profile, organisation, canFinalApprove, updateOwnProfile, signOut } = useAuth()
const toast = useToast()

const fullName = ref('')
const affiliation = ref('')
const jobTitle = ref('')
const saving = ref(false)
const signingOut = ref(false)
const saveError = ref<string | null>(null)

watch(
  profile,
  (next) => {
    if (!next) return
    fullName.value = next.full_name
    affiliation.value = next.affiliation ?? ''
    jobTitle.value = next.job_title ?? ''
  },
  { immediate: true },
)

async function handleSave() {
  saveError.value = null
  if (fullName.value.trim().length < 2) {
    saveError.value = 'Full name must be at least 2 characters.'
    return
  }

  saving.value = true
  try {
    const { error } = await updateOwnProfile({
      full_name: fullName.value,
      affiliation: affiliation.value || null,
      job_title: jobTitle.value || null,
    })

    if (error) {
      saveError.value = error
      return
    }

    toast.success('Profile updated', 'Your profile details have been saved.')
  } finally {
    saving.value = false
  }
}

async function handleSignOut() {
  signingOut.value = true
  try {
    await signOut()
    toast.info('Signed out', 'Your session has ended.')
    await router.push('/login')
  } finally {
    signingOut.value = false
  }
}
</script>

<template>
  <div v-if="profile" class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Account &amp; Profile</h2>
        <p class="mt-1 text-sm text-slate-600">
          Manage your profile information and review your server-enforced governance permissions.
        </p>
      </div>
      <AppButton variant="secondary" size="sm" :loading="signingOut" @click="handleSignOut">
        <LogOut class="h-4 w-4" aria-hidden="true" />
        Sign Out
      </AppButton>
    </div>

    <!-- Governance Identity Card -->
    <section class="rounded-lg border border-slate-200 bg-white p-5">
      <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
        <ShieldCheck class="h-4 w-4 text-brand-700" aria-hidden="true" />
        <span>Governance Identity (Server-Enforced)</span>
      </div>

      <dl class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-4 text-sm">
        <div>
          <dt class="text-xs font-medium uppercase tracking-wide text-slate-500">Assigned Role</dt>
          <dd class="mt-1.5">
            <StatusBadge :status="profile.role" :label="formatRole(profile.role)" tone="info" />
          </dd>
        </div>

        <div>
          <dt class="text-xs font-medium uppercase tracking-wide text-slate-500">Organisation</dt>
          <dd class="mt-1.5 flex items-center gap-1.5 font-medium text-slate-900">
            <Building2 class="h-4 w-4 text-slate-400 shrink-0" aria-hidden="true" />
            <span>{{ organisation?.name ?? 'Default Organisation' }}</span>
          </dd>
        </div>

        <div>
          <dt class="text-xs font-medium uppercase tracking-wide text-slate-500">
            Approval Authority
          </dt>
          <dd class="mt-1.5">
            <StatusBadge
              :status="canFinalApprove ? 'active' : 'draft'"
              :label="canFinalApprove ? 'Can Final Approve' : 'Recommendation / Request Only'"
              :tone="canFinalApprove ? 'success' : 'neutral'"
            />
          </dd>
        </div>

        <div>
          <dt class="text-xs font-medium uppercase tracking-wide text-slate-500">Account Status</dt>
          <dd class="mt-1.5 flex items-center gap-2">
            <StatusBadge :status="profile.account_status" />
            <span class="text-xs text-slate-500">Since {{ formatDate(profile.created_at) }}</span>
          </dd>
        </div>
      </dl>

      <p class="mt-4 border-t border-slate-100 pt-3 text-xs text-slate-500">
        Role, organisation association, and approval authority are protected by PostgreSQL Row Level
        Security and can only be changed by an Organisation Administrator through an audited RPC.
      </p>
    </section>

    <!-- Editable Profile Details -->
    <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
      <div>
        <h3 class="text-sm font-semibold text-slate-900">Profile Details</h3>
        <p class="mt-0.5 text-xs text-slate-500">
          This information is shown to governance reviewers when evaluating research access requests.
        </p>
      </div>

      <AlertBanner v-if="saveError" variant="error" title="Could not update profile">
        {{ saveError }}
      </AlertBanner>

      <form class="grid gap-4 sm:grid-cols-2" novalidate @submit.prevent="handleSave">
        <div class="sm:col-span-2">
          <label for="profile-email" class="block text-sm font-medium text-slate-700">
            Email address
          </label>
          <input
            id="profile-email"
            :value="profile.email"
            type="email"
            disabled
            class="mt-1.5 block w-full rounded-md border border-slate-200 bg-slate-50 px-3 py-2 text-sm text-slate-500 cursor-not-allowed"
          />
        </div>

        <div>
          <label for="profile-name" class="block text-sm font-medium text-slate-700">
            Full name <span class="text-rose-600">*</span>
          </label>
          <input
            id="profile-name"
            v-model="fullName"
            type="text"
            required
            class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="profile-affiliation" class="block text-sm font-medium text-slate-700">
            Affiliation / Institution
          </label>
          <input
            id="profile-affiliation"
            v-model="affiliation"
            type="text"
            placeholder="e.g., University Department of Epidemiology"
            class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
          />
        </div>

        <div class="sm:col-span-2">
          <label for="profile-title" class="block text-sm font-medium text-slate-700">
            Job title / Role description
          </label>
          <input
            id="profile-title"
            v-model="jobTitle"
            type="text"
            placeholder="e.g., Principal Investigator, Clinical Data Steward"
            class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
          />
        </div>

        <div class="sm:col-span-2 flex justify-end pt-2">
          <AppButton type="submit" variant="primary" :loading="saving">Save Changes</AppButton>
        </div>
      </form>
    </section>
  </div>
</template>

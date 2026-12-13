<script setup lang="ts">
import { ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { isSupabaseConfigured, supabaseEnv } from '@/lib/supabase'

const router = useRouter()
const { signUp, defaultHomeRoute } = useAuth()
const toast = useToast()

const fullName = ref('')
const affiliation = ref('')
const email = ref('')
const password = ref('')
const confirmPassword = ref('')
const submitting = ref(false)
const formError = ref<string | null>(null)
const confirmationSent = ref(false)

async function handleSubmit() {
  formError.value = null

  if (fullName.value.trim().length < 2) {
    formError.value = 'Please enter your full name (at least 2 characters).'
    return
  }
  if (!email.value.trim()) {
    formError.value = 'Please enter a valid email address.'
    return
  }
  if (password.value.length < 8) {
    formError.value = 'Password must be at least 8 characters long.'
    return
  }
  if (password.value !== confirmPassword.value) {
    formError.value = 'Passwords do not match.'
    return
  }

  submitting.value = true
  try {
    const { error, requiresEmailConfirmation } = await signUp({
      email: email.value,
      password: password.value,
      fullName: fullName.value,
      affiliation: affiliation.value,
    })

    if (error) {
      formError.value = error
      return
    }

    if (requiresEmailConfirmation) {
      confirmationSent.value = true
      toast.info('Account created', 'Check your inbox to confirm your email before signing in.')
      return
    }

    toast.success('Account created', 'Your researcher workspace is ready.')
    await router.push(defaultHomeRoute.value)
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <div class="space-y-5">
    <div>
      <h2 class="text-lg font-semibold text-slate-900">Register a Researcher account</h2>
      <p class="mt-1 text-sm text-slate-600">
        New accounts are created with the <strong class="font-medium text-slate-800">Researcher</strong>
        role. An Organisation Administrator can assign Governance Reviewer privileges after sign-up.
      </p>
    </div>

    <AlertBanner v-if="!isSupabaseConfigured" variant="warning" title="Supabase Not Configured">
      {{ supabaseEnv.issue }}
    </AlertBanner>

    <AlertBanner
      v-if="confirmationSent"
      variant="success"
      title="Check your email to confirm registration"
    >
      We sent a confirmation link to <span class="font-medium">{{ email }}</span>. Once confirmed,
      return to the sign-in page to access HealthCommons.
    </AlertBanner>

    <AlertBanner v-if="formError" variant="error" title="Registration failed">
      {{ formError }}
    </AlertBanner>

    <form v-if="!confirmationSent" class="space-y-4" novalidate @submit.prevent="handleSubmit">
      <div>
        <label for="reg-name" class="block text-sm font-medium text-slate-700">
          Full name <span class="text-rose-600">*</span>
        </label>
        <input
          id="reg-name"
          v-model="fullName"
          type="text"
          autocomplete="name"
          required
          placeholder="Dr. Amina Okafor"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <div>
        <label for="reg-affiliation" class="block text-sm font-medium text-slate-700">
          Affiliation / Institution
        </label>
        <input
          id="reg-affiliation"
          v-model="affiliation"
          type="text"
          autocomplete="organization"
          placeholder="School of Public Health"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <div>
        <label for="reg-email" class="block text-sm font-medium text-slate-700">
          Email address <span class="text-rose-600">*</span>
        </label>
        <input
          id="reg-email"
          v-model="email"
          type="email"
          autocomplete="email"
          required
          placeholder="researcher@university.edu"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <div>
        <label for="reg-password" class="block text-sm font-medium text-slate-700">
          Password <span class="text-rose-600">*</span>
        </label>
        <input
          id="reg-password"
          v-model="password"
          type="password"
          autocomplete="new-password"
          required
          placeholder="At least 8 characters"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <div>
        <label for="reg-confirm" class="block text-sm font-medium text-slate-700">
          Confirm password <span class="text-rose-600">*</span>
        </label>
        <input
          id="reg-confirm"
          v-model="confirmPassword"
          type="password"
          autocomplete="new-password"
          required
          placeholder="Re-enter password"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <AppButton
        type="submit"
        variant="primary"
        full-width
        :loading="submitting"
        :disabled="!isSupabaseConfigured"
      >
        Create Researcher Account
      </AppButton>
    </form>

    <p class="border-t border-slate-200 pt-4 text-center text-sm text-slate-600">
      Already have an account?
      <RouterLink to="/login" class="font-medium text-brand-700 hover:text-brand-800 underline">
        Sign in
      </RouterLink>
    </p>
  </div>
</template>

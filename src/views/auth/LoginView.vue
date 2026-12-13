<script setup lang="ts">
import { ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { isSupabaseConfigured, supabaseEnv } from '@/lib/supabase'

const route = useRoute()
const router = useRouter()
const { signIn, defaultHomeRoute } = useAuth()
const toast = useToast()

const email = ref('')
const password = ref('')
const submitting = ref(false)
const formError = ref<string | null>(null)

async function handleSubmit() {
  formError.value = null

  if (!email.value.trim() || !password.value) {
    formError.value = 'Please enter both your email address and password.'
    return
  }

  submitting.value = true
  try {
    const { error } = await signIn(email.value, password.value)
    if (error) {
      formError.value = error
      return
    }

    toast.success('Signed in', 'Welcome back to HealthCommons.')
    const redirect = typeof route.query.redirect === 'string' ? route.query.redirect : null
    if (redirect && redirect.startsWith('/') && !redirect.startsWith('//')) {
      await router.push(redirect)
    } else {
      await router.push(defaultHomeRoute.value)
    }
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <div class="space-y-5">
    <div>
      <h2 class="text-lg font-semibold text-slate-900">Sign in to your workspace</h2>
      <p class="mt-1 text-sm text-slate-600">
        Access researcher request tools or governance stewardship views according to your assigned role.
      </p>
    </div>

    <AlertBanner v-if="!isSupabaseConfigured" variant="warning" title="Supabase Not Configured">
      {{ supabaseEnv.issue }}
    </AlertBanner>

    <AlertBanner v-if="formError" variant="error" title="Sign-in failed">
      {{ formError }}
    </AlertBanner>

    <form class="space-y-4" novalidate @submit.prevent="handleSubmit">
      <div>
        <label for="login-email" class="block text-sm font-medium text-slate-700">
          Email address
        </label>
        <input
          id="login-email"
          v-model="email"
          type="email"
          autocomplete="email"
          required
          placeholder="name@organisation.org"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
        />
      </div>

      <div>
        <label for="login-password" class="block text-sm font-medium text-slate-700">
          Password
        </label>
        <input
          id="login-password"
          v-model="password"
          type="password"
          autocomplete="current-password"
          required
          placeholder="Enter your password"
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
        Sign In
      </AppButton>
    </form>

    <p class="border-t border-slate-200 pt-4 text-center text-sm text-slate-600">
      Need a researcher account?
      <RouterLink to="/register" class="font-medium text-brand-700 hover:text-brand-800 underline">
        Register here
      </RouterLink>
    </p>
  </div>
</template>

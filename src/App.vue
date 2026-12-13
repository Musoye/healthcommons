<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink, RouterView, useRoute } from 'vue-router'
import { Loader2, ShieldCheck } from 'lucide-vue-next'
import AppShell from '@/components/layout/AppShell.vue'
import AuthLayout from '@/components/layout/AuthLayout.vue'
import ToastContainer from '@/components/ui/ToastContainer.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { useAuth } from '@/composables/useAuth'

const route = useRoute()
const { initialized, isAuthenticated } = useAuth()

const isAuthLayout = computed(() => route.meta.layout === 'auth')
</script>

<template>
  <div v-if="!initialized" class="min-h-screen flex flex-col items-center justify-center bg-slate-50 gap-3 text-slate-600">
    <Loader2 class="h-6 w-6 animate-spin text-brand-700" aria-hidden="true" />
    <p class="text-sm font-medium">Loading HealthCommons workspace…</p>
  </div>

  <AuthLayout v-else-if="isAuthLayout">
    <RouterView />
  </AuthLayout>

  <AppShell v-else-if="isAuthenticated">
    <RouterView />
  </AppShell>

  <!-- Public utility layout (e.g., /design-system or 404 when signed out) -->
  <div v-else class="min-h-screen flex flex-col bg-slate-50 text-slate-900">
    <header class="flex h-16 items-center justify-between border-b border-slate-200 bg-white px-4 sm:px-6">
      <div class="flex items-center gap-2.5">
        <div class="flex h-8 w-8 items-center justify-center rounded-md bg-brand-700 text-white">
          <ShieldCheck class="h-4.5 w-4.5" aria-hidden="true" />
        </div>
        <span class="text-sm font-semibold text-slate-900">HealthCommons</span>
      </div>
      <div class="flex items-center gap-2">
        <RouterLink to="/login">
          <AppButton variant="secondary" size="sm">Sign In</AppButton>
        </RouterLink>
        <RouterLink to="/register">
          <AppButton variant="primary" size="sm">Register</AppButton>
        </RouterLink>
      </div>
    </header>
    <main class="flex-1 p-4 sm:p-6 lg:p-8">
      <div class="mx-auto max-w-6xl">
        <RouterView />
      </div>
    </main>
  </div>

  <ToastContainer />
</template>

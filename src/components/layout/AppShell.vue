<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Building2, LogOut, Menu, ShieldAlert, ShieldCheck, X } from 'lucide-vue-next'
import RoleNav from './RoleNav.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { formatRole } from '@/lib/formatters'

const route = useRoute()
const router = useRouter()
const { profile, organisation, role, signOut } = useAuth()
const toast = useToast()

const mobileMenuOpen = ref(false)
const signingOut = ref(false)

const pageTitle = computed(() => (route.meta.title as string) || 'HealthCommons')
const effectiveRole = computed(() => role.value ?? 'researcher')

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
  <div class="min-h-screen flex flex-col bg-slate-50 text-slate-900">
    <!-- Persistent synthetic demonstration disclaimer -->
    <div class="bg-slate-900 text-slate-100 border-b border-slate-800 px-4 py-1.5 text-xs">
      <div class="mx-auto flex max-w-7xl items-center justify-between gap-3">
        <div class="flex items-center gap-2">
          <ShieldAlert class="h-3.5 w-3.5 text-amber-400 shrink-0" aria-hidden="true" />
          <span>
            <strong class="font-semibold text-white">Synthetic Demonstration Environment</strong>
            — Governance metadata &amp; synthetic consent records only. Do not enter real patient information.
          </span>
        </div>
        <span class="hidden sm:inline font-meta text-[11px] text-slate-400">MVP v0.1</span>
      </div>
    </div>

    <div class="flex flex-1 min-h-0">
      <!-- Desktop Sidebar -->
      <aside class="hidden lg:flex lg:w-64 lg:flex-col lg:border-r lg:border-slate-200 lg:bg-white">
        <div class="flex h-16 items-center gap-2.5 border-b border-slate-200 px-5">
          <div class="flex h-8 w-8 items-center justify-center rounded-md bg-brand-700 text-white">
            <ShieldCheck class="h-4.5 w-4.5" aria-hidden="true" />
          </div>
          <div class="min-w-0">
            <p class="text-sm font-semibold tracking-tight text-slate-900">HealthCommons</p>
            <p class="truncate text-[11px] text-slate-500">Data Governance</p>
          </div>
        </div>
        <RoleNav :role="effectiveRole" />
      </aside>

      <!-- Mobile Drawer -->
      <div
        v-if="mobileMenuOpen"
        class="fixed inset-0 z-40 flex lg:hidden"
        role="dialog"
        aria-modal="true"
        aria-label="Navigation menu"
      >
        <div
          class="fixed inset-0 bg-slate-900/40"
          aria-hidden="true"
          @click="mobileMenuOpen = false"
        />
        <aside class="relative z-10 flex w-72 max-w-[85vw] flex-col bg-white shadow-xl">
          <div class="flex h-16 items-center justify-between border-b border-slate-200 px-5">
            <div class="flex items-center gap-2.5">
              <div class="flex h-8 w-8 items-center justify-center rounded-md bg-brand-700 text-white">
                <ShieldCheck class="h-4.5 w-4.5" aria-hidden="true" />
              </div>
              <span class="text-sm font-semibold text-slate-900">HealthCommons</span>
            </div>
            <button
              type="button"
              class="rounded p-1.5 text-slate-500 hover:bg-slate-100 cursor-pointer"
              aria-label="Close navigation menu"
              @click="mobileMenuOpen = false"
            >
              <X class="h-5 w-5" aria-hidden="true" />
            </button>
          </div>
          <RoleNav :role="effectiveRole" @navigate="mobileMenuOpen = false" />
        </aside>
      </div>

      <!-- Main Column -->
      <div class="flex flex-1 flex-col min-w-0">
        <header class="sticky top-0 z-20 flex h-16 items-center justify-between gap-4 border-b border-slate-200 bg-white px-4 sm:px-6">
          <div class="flex items-center gap-3 min-w-0">
            <button
              type="button"
              class="rounded-md p-2 text-slate-600 hover:bg-slate-100 lg:hidden cursor-pointer"
              aria-label="Open navigation menu"
              @click="mobileMenuOpen = true"
            >
              <Menu class="h-5 w-5" aria-hidden="true" />
            </button>
            <div class="min-w-0">
              <h1 class="truncate text-base font-semibold text-slate-900">{{ pageTitle }}</h1>
              <div class="hidden sm:flex items-center gap-1.5 text-xs text-slate-500">
                <Building2 class="h-3.5 w-3.5 text-slate-400" aria-hidden="true" />
                <span>{{ organisation?.name ?? 'Metro Community Health Trust' }}</span>
                <span aria-hidden="true">·</span>
                <span>{{ formatRole(effectiveRole) }}</span>
              </div>
            </div>
          </div>

          <div class="flex items-center gap-3">
            <div v-if="profile" class="hidden md:block text-right">
              <p class="text-xs font-semibold text-slate-900 leading-tight">
                {{ profile.full_name }}
              </p>
              <p class="text-[11px] text-slate-500 leading-tight">{{ profile.email }}</p>
            </div>
            <AppButton
              variant="secondary"
              size="sm"
              :loading="signingOut"
              @click="handleSignOut"
            >
              <LogOut class="h-3.5 w-3.5" aria-hidden="true" />
              <span class="hidden sm:inline">Sign Out</span>
            </AppButton>
          </div>
        </header>

        <main class="flex-1 p-4 sm:p-6 lg:p-8">
          <div class="mx-auto max-w-6xl">
            <slot />
          </div>
        </main>
      </div>
    </div>
  </div>
</template>

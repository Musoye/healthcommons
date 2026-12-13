<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { ShieldAlert, ShieldCheck } from 'lucide-vue-next'
</script>

<template>
  <div class="min-h-screen flex flex-col bg-slate-50 text-slate-900">
    <!-- Persistent synthetic demonstration banner -->
    <div class="bg-slate-900 text-slate-100 border-b border-slate-800 px-4 py-1.5 text-xs">
      <div class="mx-auto flex max-w-5xl items-center justify-between gap-3">
        <div class="flex items-center gap-2">
          <ShieldAlert class="h-3.5 w-3.5 text-amber-400 shrink-0" aria-hidden="true" />
          <span>
            <strong class="font-semibold text-white">Synthetic Demonstration Environment</strong>
            — Metadata &amp; synthetic consent records only. Never enter real patient information.
          </span>
        </div>
        <RouterLink
          to="/design-system"
          class="hidden sm:inline font-meta text-[11px] text-slate-300 underline hover:text-white"
        >
          Design System
        </RouterLink>
      </div>
    </div>

    <main class="flex flex-1 items-center justify-center px-4 py-10">
      <div class="w-full max-w-md space-y-6">
        <div class="flex flex-col items-center text-center">
          <div class="flex h-11 w-11 items-center justify-center rounded-lg bg-brand-700 text-white shadow-xs">
            <ShieldCheck class="h-6 w-6" aria-hidden="true" />
          </div>
          <h1 class="mt-3 text-xl font-semibold tracking-tight text-slate-900">HealthCommons</h1>
          <p class="mt-1 text-xs text-slate-500">
            Community-Governed Health Data Access &amp; Responsible Reuse
          </p>
        </div>

        <div class="rounded-lg border border-slate-200 bg-white p-6 sm:p-7 shadow-xs">
          <slot />
        </div>

        <p class="text-center text-xs text-slate-500">
          All access control and audit boundaries are enforced server-side via PostgreSQL Row Level Security.
        </p>
      </div>
    </main>
  </div>
</template>

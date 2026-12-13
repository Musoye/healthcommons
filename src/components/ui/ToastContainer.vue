<script setup lang="ts">
import { AlertCircle, AlertTriangle, CheckCircle2, Info, X } from 'lucide-vue-next'
import { useToast, type ToastTone } from '@/composables/useToast'

const { toasts, dismissToast } = useToast()

const toneClasses: Record<ToastTone, string> = {
  info: 'border-sky-200 bg-white text-slate-900',
  success: 'border-emerald-200 bg-white text-slate-900',
  warning: 'border-amber-200 bg-white text-slate-900',
  error: 'border-rose-200 bg-white text-slate-900',
}

const iconColor: Record<ToastTone, string> = {
  info: 'text-sky-600',
  success: 'text-emerald-600',
  warning: 'text-amber-600',
  error: 'text-rose-600',
}

function getIcon(tone: ToastTone) {
  switch (tone) {
    case 'success':
      return CheckCircle2
    case 'warning':
      return AlertTriangle
    case 'error':
      return AlertCircle
    default:
      return Info
  }
}
</script>

<template>
  <div
    class="pointer-events-none fixed bottom-4 right-4 z-50 flex w-full max-w-sm flex-col gap-2.5 px-4 sm:px-0"
    aria-live="polite"
    aria-atomic="true"
  >
    <div
      v-for="toast in toasts"
      :key="toast.id"
      role="status"
      :class="[
        'pointer-events-auto flex items-start gap-3 rounded-lg border px-4 py-3 shadow-md',
        toneClasses[toast.tone],
      ]"
    >
      <component
        :is="getIcon(toast.tone)"
        :class="['h-4 w-4 mt-0.5 shrink-0', iconColor[toast.tone]]"
        aria-hidden="true"
      />
      <div class="min-w-0 flex-1">
        <p class="text-sm font-semibold text-slate-900">{{ toast.title }}</p>
        <p v-if="toast.message" class="mt-0.5 text-xs text-slate-600">{{ toast.message }}</p>
      </div>
      <button
        type="button"
        class="rounded p-0.5 text-slate-400 hover:bg-slate-100 hover:text-slate-600 cursor-pointer"
        aria-label="Dismiss notification"
        @click="dismissToast(toast.id)"
      >
        <X class="h-4 w-4" aria-hidden="true" />
      </button>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { BadgeTone } from '@/types/ui'
import { formatStatusLabel, getStatusTone } from '@/lib/formatters'

const props = withDefaults(
  defineProps<{
    status: string
    label?: string
    tone?: BadgeTone
    mono?: boolean
  }>(),
  {
    label: undefined,
    tone: undefined,
    mono: false,
  },
)

const resolvedTone = computed<BadgeTone>(() => props.tone ?? getStatusTone(props.status))
const resolvedLabel = computed(() => props.label ?? formatStatusLabel(props.status))

const toneClasses: Record<BadgeTone, string> = {
  neutral: 'bg-slate-100 text-slate-700 border-slate-200',
  info: 'bg-sky-50 text-sky-800 border-sky-200',
  success: 'bg-emerald-50 text-emerald-800 border-emerald-200',
  warning: 'bg-amber-50 text-amber-900 border-amber-200',
  danger: 'bg-rose-50 text-rose-800 border-rose-200',
}

const dotClasses: Record<BadgeTone, string> = {
  neutral: 'bg-slate-500',
  info: 'bg-sky-600',
  success: 'bg-emerald-600',
  warning: 'bg-amber-600',
  danger: 'bg-rose-600',
}
</script>

<template>
  <span
    :class="[
      'inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-medium border whitespace-nowrap',
      toneClasses[resolvedTone],
      mono ? 'font-meta uppercase tracking-wide' : '',
    ]"
  >
    <span
      :class="['h-1.5 w-1.5 rounded-full shrink-0', dotClasses[resolvedTone]]"
      aria-hidden="true"
    />
    {{ resolvedLabel }}
  </span>
</template>

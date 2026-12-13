<script setup lang="ts">
import { computed } from 'vue'
import { AlertCircle, AlertTriangle, CheckCircle2, Info, X } from 'lucide-vue-next'

type BannerVariant = 'info' | 'success' | 'warning' | 'error'

const props = withDefaults(
  defineProps<{
    variant?: BannerVariant
    title?: string
    dismissible?: boolean
  }>(),
  {
    variant: 'info',
    title: undefined,
    dismissible: false,
  },
)

const emit = defineEmits<{
  dismiss: []
}>()

const variantStyles: Record<BannerVariant, string> = {
  info: 'bg-sky-50 border-sky-200 text-sky-900',
  success: 'bg-emerald-50 border-emerald-200 text-emerald-900',
  warning: 'bg-amber-50 border-amber-200 text-amber-950',
  error: 'bg-rose-50 border-rose-200 text-rose-900',
}

const iconColor: Record<BannerVariant, string> = {
  info: 'text-sky-700',
  success: 'text-emerald-700',
  warning: 'text-amber-700',
  error: 'text-rose-700',
}

const iconComponent = computed(() => {
  switch (props.variant) {
    case 'success':
      return CheckCircle2
    case 'warning':
      return AlertTriangle
    case 'error':
      return AlertCircle
    default:
      return Info
  }
})

const ariaRole = computed(() =>
  props.variant === 'error' || props.variant === 'warning' ? 'alert' : 'status',
)
</script>

<template>
  <div
    :role="ariaRole"
    :class="['flex items-start gap-3 rounded-lg border px-4 py-3 text-sm', variantStyles[variant]]"
  >
    <component
      :is="iconComponent"
      :class="['h-4 w-4 mt-0.5 shrink-0', iconColor[variant]]"
      aria-hidden="true"
    />
    <div class="min-w-0 flex-1">
      <p v-if="title" class="font-semibold leading-5">{{ title }}</p>
      <div :class="title ? 'mt-1 text-sm/relaxed opacity-90' : 'text-sm/relaxed'">
        <slot />
      </div>
    </div>
    <button
      v-if="dismissible"
      type="button"
      class="rounded p-1 opacity-70 hover:opacity-100 cursor-pointer"
      aria-label="Dismiss notification"
      @click="emit('dismiss')"
    >
      <X class="h-4 w-4" aria-hidden="true" />
    </button>
  </div>
</template>

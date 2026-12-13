<script setup lang="ts">
import type { Component } from 'vue'
import { FolderOpen } from 'lucide-vue-next'

withDefaults(
  defineProps<{
    title: string
    description: string
    icon?: Component
  }>(),
  {
    icon: undefined,
  },
)
</script>

<template>
  <div
    class="flex flex-col items-center justify-center rounded-lg border border-dashed border-slate-300 bg-white px-6 py-12 text-center"
  >
    <div
      class="flex h-11 w-11 items-center justify-center rounded-full bg-slate-100 text-slate-500"
    >
      <component :is="icon ?? FolderOpen" class="h-5 w-5" aria-hidden="true" />
    </div>
    <h3 class="mt-4 text-sm font-semibold text-slate-900">{{ title }}</h3>
    <p class="mt-1.5 max-w-md text-sm text-slate-600">{{ description }}</p>
    <div v-if="$slots.action" class="mt-5">
      <slot name="action" />
    </div>
  </div>
</template>

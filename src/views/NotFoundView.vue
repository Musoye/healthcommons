<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { FileQuestion } from 'lucide-vue-next'
import EmptyState from '@/components/ui/EmptyState.vue'
import AppButton from '@/components/ui/AppButton.vue'
</script>

<template>
  <div class="mx-auto max-w-lg py-12">
    <EmptyState
      :icon="FileQuestion"
      title="Page not found"
      description="The governance route you requested does not exist or is not available in this workspace."
    >
      <template #action>
        <RouterLink to="/governance">
          <AppButton variant="primary" size="sm">Return to Dashboard</AppButton>
        </RouterLink>
      </template>
    </EmptyState>
  </div>
</template>

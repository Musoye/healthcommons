<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { X } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import { toDomainCode } from '@/lib/datasetFilters'

const props = withDefaults(
  defineProps<{
    open: boolean
    saving?: boolean
    serverError?: string | null
  }>(),
  {
    saving: false,
    serverError: null,
  },
)

const emit = defineEmits<{
  close: []
  save: [payload: { name: string; code: string; description: string | null }]
}>()

const name = ref('')
const description = ref('')
const validationError = ref<string | null>(null)

const generatedCode = computed(() => toDomainCode(name.value))

watch(
  () => props.open,
  (isOpen) => {
    if (isOpen) {
      name.value = ''
      description.value = ''
      validationError.value = null
    }
  },
)

function handleSubmit() {
  validationError.value = null
  if (name.value.trim().length < 2) {
    validationError.value = 'Domain name must be at least 2 characters.'
    return
  }
  if (!generatedCode.value) {
    validationError.value = 'Domain name must include letters or numbers to generate a valid code.'
    return
  }
  emit('save', {
    name: name.value.trim(),
    code: generatedCode.value,
    description: description.value.trim() || null,
  })
}

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'Escape' && props.open && !props.saving) {
    emit('close')
  }
}

onMounted(() => window.addEventListener('keydown', onKeydown))
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <Teleport to="body">
    <div
      v-if="open"
      class="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/50 p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby="domain-modal-title"
      @click.self="!saving && emit('close')"
    >
      <div class="w-full max-w-md rounded-lg border border-slate-200 bg-white shadow-lg">
        <div class="flex items-start justify-between gap-4 border-b border-slate-200 px-5 py-4">
          <div>
            <h2 id="domain-modal-title" class="text-base font-semibold text-slate-900">
              Add Health Domain
            </h2>
            <p class="mt-0.5 text-xs text-slate-500">
              Configure a new dataset category without changing application code.
            </p>
          </div>
          <button
            type="button"
            class="rounded p-1 text-slate-400 hover:bg-slate-100 hover:text-slate-600 cursor-pointer"
            aria-label="Close modal"
            :disabled="saving"
            @click="emit('close')"
          >
            <X class="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <form id="health-domain-form" class="px-5 py-4 space-y-4" @submit.prevent="handleSubmit">
          <AlertBanner v-if="validationError" variant="warning">
            {{ validationError }}
          </AlertBanner>
          <AlertBanner v-if="serverError" variant="error">
            {{ serverError }}
          </AlertBanner>

          <div>
            <label for="hd-name" class="block text-sm font-medium text-slate-700">
              Domain name <span class="text-rose-600">*</span>
            </label>
            <input
              id="hd-name"
              v-model="name"
              type="text"
              required
              placeholder="e.g., Infectious Disease Surveillance"
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
            <p v-if="generatedCode" class="mt-1 text-xs text-slate-500">
              Domain code: <span class="font-meta text-slate-700">{{ generatedCode }}</span>
            </p>
          </div>

          <div>
            <label for="hd-desc" class="block text-sm font-medium text-slate-700">
              Description
            </label>
            <textarea
              id="hd-desc"
              v-model="description"
              rows="2"
              placeholder="Brief overview of datasets categorised under this domain."
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>
        </form>

        <div class="flex items-center justify-end gap-2.5 border-t border-slate-200 bg-slate-50 px-5 py-3.5 rounded-b-lg">
          <AppButton variant="secondary" size="sm" :disabled="saving" @click="emit('close')">
            Cancel
          </AppButton>
          <AppButton
            type="submit"
            form="health-domain-form"
            variant="primary"
            size="sm"
            :loading="saving"
          >
            Add Domain
          </AppButton>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { ShieldAlert, X } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import type { DatasetUpsertInput } from '@/services/datasets.service'
import type { DatasetRow, HealthDomainRow, ResearchPurposeRow } from '@/types/database'
import type { DatasetStatus, SensitivityLevel } from '@/types/ui'

const props = withDefaults(
  defineProps<{
    open: boolean
    dataset?: DatasetRow | null
    domains: HealthDomainRow[]
    purposes: ResearchPurposeRow[]
    saving?: boolean
    serverError?: string | null
  }>(),
  {
    dataset: null,
    saving: false,
    serverError: null,
  },
)

const emit = defineEmits<{
  close: []
  save: [payload: DatasetUpsertInput]
}>()

const isEditMode = computed(() => Boolean(props.dataset))

const name = ref('')
const healthDomainId = ref('')
const sensitivityLevel = ref<SensitivityLevel>('moderate')
const dataOwner = ref('')
const status = ref<DatasetStatus>('draft')
const description = ref('')
const consentRequirements = ref('')
const selectedPurposes = ref<string[]>([])
const validationError = ref<string | null>(null)

function resetForm() {
  validationError.value = null
  if (props.dataset) {
    name.value = props.dataset.name
    healthDomainId.value = props.dataset.health_domain_id
    sensitivityLevel.value = props.dataset.sensitivity_level
    dataOwner.value = props.dataset.data_owner
    status.value = props.dataset.status
    description.value = props.dataset.description
    consentRequirements.value = props.dataset.consent_requirements
    selectedPurposes.value = [...props.dataset.permitted_purposes]
  } else {
    name.value = ''
    healthDomainId.value = props.domains[0]?.id ?? ''
    sensitivityLevel.value = 'moderate'
    dataOwner.value = ''
    status.value = 'draft'
    description.value = ''
    consentRequirements.value = ''
    selectedPurposes.value = []
  }
}

watch(
  () => [props.open, props.dataset] as const,
  ([isOpen]) => {
    if (isOpen) {
      resetForm()
    }
  },
  { immediate: true },
)

function togglePurpose(code: string) {
  if (selectedPurposes.value.includes(code)) {
    selectedPurposes.value = selectedPurposes.value.filter((item) => item !== code)
  } else {
    selectedPurposes.value = [...selectedPurposes.value, code]
  }
}

function handleSubmit() {
  validationError.value = null

  if (name.value.trim().length < 3) {
    validationError.value = 'Dataset name must be at least 3 characters.'
    return
  }
  if (!healthDomainId.value) {
    validationError.value = 'Please select a health domain.'
    return
  }
  if (dataOwner.value.trim().length < 2) {
    validationError.value = 'Please specify the responsible data owner or clinical unit.'
    return
  }
  if (description.value.trim().length < 10) {
    validationError.value = 'Description must be at least 10 characters.'
    return
  }
  if (selectedPurposes.value.length === 0) {
    validationError.value = 'Select at least one permitted research purpose.'
    return
  }
  if (consentRequirements.value.trim().length < 5) {
    validationError.value = 'Provide a brief summary of consent requirements.'
    return
  }

  emit('save', {
    name: name.value.trim(),
    health_domain_id: healthDomainId.value,
    sensitivity_level: sensitivityLevel.value,
    data_owner: dataOwner.value.trim(),
    status: status.value,
    description: description.value.trim(),
    permitted_purposes: [...selectedPurposes.value],
    consent_requirements: consentRequirements.value.trim(),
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
      aria-labelledby="dataset-modal-title"
      @click.self="!saving && emit('close')"
    >
      <div
        class="flex max-h-[90vh] w-full max-w-2xl flex-col rounded-lg border border-slate-200 bg-white shadow-xl"
      >
        <div class="flex items-start justify-between gap-4 border-b border-slate-200 px-6 py-4">
          <div>
            <h2 id="dataset-modal-title" class="text-base font-semibold text-slate-900">
              {{ isEditMode ? 'Edit Dataset Metadata' : 'Register New Dataset' }}
            </h2>
            <p class="mt-0.5 text-xs text-slate-500">
              Record governance metadata only. Do not include patient identifiers or clinical records.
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

        <form id="dataset-metadata-form" class="flex-1 overflow-y-auto px-6 py-5 space-y-5" @submit.prevent="handleSubmit">
          <AlertBanner v-if="validationError" variant="warning">
            {{ validationError }}
          </AlertBanner>
          <AlertBanner v-if="serverError" variant="error" title="Unable to save dataset">
            {{ serverError }}
          </AlertBanner>

          <div class="grid gap-4 sm:grid-cols-2">
            <div class="sm:col-span-2">
              <label for="ds-name" class="block text-sm font-medium text-slate-700">
                Dataset name <span class="text-rose-600">*</span>
              </label>
              <input
                id="ds-name"
                v-model="name"
                type="text"
                required
                placeholder="e.g., Synthetic Perinatal Care Outcomes 2026"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="ds-domain" class="block text-sm font-medium text-slate-700">
                Health domain <span class="text-rose-600">*</span>
              </label>
              <select
                id="ds-domain"
                v-model="healthDomainId"
                required
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="" disabled>Select health domain</option>
                <option v-for="domain in domains" :key="domain.id" :value="domain.id">
                  {{ domain.name }}
                </option>
              </select>
            </div>

            <div>
              <label for="ds-sensitivity" class="block text-sm font-medium text-slate-700">
                Sensitivity classification <span class="text-rose-600">*</span>
              </label>
              <select
                id="ds-sensitivity"
                v-model="sensitivityLevel"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="low">Low Sensitivity</option>
                <option value="moderate">Moderate Sensitivity</option>
                <option value="high">High Sensitivity (Ethics ref required)</option>
                <option value="restricted">Restricted (Strict safeguards)</option>
              </select>
            </div>

            <div>
              <label for="ds-owner" class="block text-sm font-medium text-slate-700">
                Data owner / steward unit <span class="text-rose-600">*</span>
              </label>
              <input
                id="ds-owner"
                v-model="dataOwner"
                type="text"
                required
                placeholder="e.g., Maternal & Perinatal Health Directorate"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="ds-status" class="block text-sm font-medium text-slate-700">
                Dataset status <span class="text-rose-600">*</span>
              </label>
              <select
                id="ds-status"
                v-model="status"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="draft">Draft (hidden from researchers)</option>
                <option value="active">Active (discoverable in catalogue)</option>
                <option value="suspended">Suspended (temporarily unavailable)</option>
                <option value="archived">Archived (retired)</option>
              </select>
            </div>

            <div class="sm:col-span-2">
              <label for="ds-description" class="block text-sm font-medium text-slate-700">
                Dataset description (metadata only) <span class="text-rose-600">*</span>
              </label>
              <textarea
                id="ds-description"
                v-model="description"
                rows="3"
                required
                placeholder="Describe cohort scope, summary indicators, and synthetic coverage without entering real patient information."
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div class="sm:col-span-2">
              <fieldset>
                <legend class="block text-sm font-medium text-slate-700">
                  Permitted research purposes <span class="text-rose-600">*</span>
                </legend>
                <p class="mt-0.5 text-xs text-slate-500">
                  Used directly by the <span class="font-meta">cpbac-v1.0.0</span> policy engine to evaluate purpose alignment.
                </p>
                <div class="mt-2.5 grid gap-2 sm:grid-cols-2">
                  <label
                    v-for="purpose in purposes"
                    :key="purpose.code"
                    :class="[
                      'flex items-start gap-2.5 rounded-md border p-2.5 text-xs cursor-pointer transition-colors',
                      selectedPurposes.includes(purpose.code)
                        ? 'border-brand-600 bg-brand-50/50'
                        : 'border-slate-200 bg-white hover:bg-slate-50',
                    ]"
                  >
                    <input
                      type="checkbox"
                      :checked="selectedPurposes.includes(purpose.code)"
                      class="mt-0.5 h-4 w-4 rounded border-slate-300 text-brand-700 focus:ring-brand-700"
                      @change="togglePurpose(purpose.code)"
                    />
                    <span class="min-w-0">
                      <span class="block font-medium text-slate-900">
                        {{ purpose.label }}
                        <span
                          v-if="purpose.is_commercial"
                          class="ml-1 rounded bg-amber-100 px-1 py-0.5 text-[10px] font-semibold text-amber-900"
                        >
                          Commercial
                        </span>
                      </span>
                      <span class="block font-meta text-[11px] text-slate-500">{{ purpose.code }}</span>
                    </span>
                  </label>
                </div>
              </fieldset>
            </div>

            <div class="sm:col-span-2">
              <label for="ds-consent-req" class="block text-sm font-medium text-slate-700">
                Consent requirements summary <span class="text-rose-600">*</span>
              </label>
              <textarea
                id="ds-consent-req"
                v-model="consentRequirements"
                rows="2"
                required
                placeholder="e.g., Requires active maternal cohort consent, ethics approval reference, and non-commercial use."
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>
          </div>

          <div class="flex items-start gap-2 rounded-md border border-slate-200 bg-slate-50 p-3 text-xs text-slate-600">
            <ShieldAlert class="h-4 w-4 text-amber-600 shrink-0 mt-0.5" aria-hidden="true" />
            <span>
              Remember: Only metadata is stored in HealthCommons. Never paste real patient data or clinical records into descriptions.
            </span>
          </div>
        </form>

        <div class="flex items-center justify-end gap-2.5 border-t border-slate-200 bg-slate-50 px-6 py-3.5 rounded-b-lg">
          <AppButton variant="secondary" size="sm" :disabled="saving" @click="emit('close')">
            Cancel
          </AppButton>
          <AppButton
            type="submit"
            form="dataset-metadata-form"
            variant="primary"
            size="sm"
            :loading="saving"
          >
            {{ isEditMode ? 'Save Changes' : 'Register Dataset' }}
          </AppButton>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { ShieldAlert, X } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import type { ConsentUpsertInput } from '@/services/consents.service'
import type { ConsentRecordRow, DatasetRow, ResearchPurposeRow } from '@/types/database'
import type { ConsentStatus } from '@/types/ui'

const props = withDefaults(
  defineProps<{
    open: boolean
    consent?: ConsentRecordRow | null
    datasets: DatasetRow[]
    purposes: ResearchPurposeRow[]
    saving?: boolean
    serverError?: string | null
  }>(),
  {
    consent: null,
    saving: false,
    serverError: null,
  },
)

const emit = defineEmits<{
  close: []
  save: [payload: ConsentUpsertInput]
}>()

const isEditMode = computed(() => Boolean(props.consent))

const consentReference = ref('')
const datasetId = ref('')
const effectiveDate = ref('')
const expiryDate = ref('')
const status = ref<ConsentStatus>('active')
const maxDurationDays = ref<string>('')
const requiresEthicsApproval = ref(false)
const permittedPurposes = ref<string[]>([])
const prohibitedPurposes = ref<string[]>([])
const restrictionsSummary = ref('')
const validationError = ref<string | null>(null)

function todayIso(): string {
  return new Date().toISOString().slice(0, 10)
}

function resetForm() {
  validationError.value = null
  if (props.consent) {
    consentReference.value = props.consent.consent_reference
    datasetId.value = props.consent.dataset_id
    effectiveDate.value = props.consent.effective_date
    expiryDate.value = props.consent.expiry_date ?? ''
    status.value = props.consent.status
    maxDurationDays.value =
      props.consent.max_duration_days != null ? String(props.consent.max_duration_days) : ''
    requiresEthicsApproval.value = props.consent.requires_ethics_approval
    permittedPurposes.value = [...props.consent.permitted_purposes]
    prohibitedPurposes.value = [...props.consent.prohibited_purposes]
    restrictionsSummary.value = props.consent.restrictions_summary ?? ''
  } else {
    consentReference.value = ''
    datasetId.value = props.datasets[0]?.id ?? ''
    effectiveDate.value = todayIso()
    expiryDate.value = ''
    status.value = 'active'
    maxDurationDays.value = '180'
    requiresEthicsApproval.value = false
    permittedPurposes.value = []
    prohibitedPurposes.value = ['commercial_product_dev']
    restrictionsSummary.value = ''
  }
}

watch(
  () => [props.open, props.consent] as const,
  ([isOpen]) => {
    if (isOpen) {
      resetForm()
    }
  },
  { immediate: true },
)

function togglePermitted(code: string) {
  if (permittedPurposes.value.includes(code)) {
    permittedPurposes.value = permittedPurposes.value.filter((item) => item !== code)
  } else {
    permittedPurposes.value = [...permittedPurposes.value, code]
    prohibitedPurposes.value = prohibitedPurposes.value.filter((item) => item !== code)
  }
}

function toggleProhibited(code: string) {
  if (prohibitedPurposes.value.includes(code)) {
    prohibitedPurposes.value = prohibitedPurposes.value.filter((item) => item !== code)
  } else {
    prohibitedPurposes.value = [...prohibitedPurposes.value, code]
    permittedPurposes.value = permittedPurposes.value.filter((item) => item !== code)
  }
}

function handleSubmit() {
  validationError.value = null

  if (consentReference.value.trim().length < 3) {
    validationError.value = 'Consent reference must be at least 3 characters (e.g., CONSENT-MCH-2026-002).'
    return
  }
  if (!datasetId.value) {
    validationError.value = 'Select the dataset governed by this consent record.'
    return
  }
  if (!effectiveDate.value) {
    validationError.value = 'Provide an effective date.'
    return
  }
  if (expiryDate.value && expiryDate.value < effectiveDate.value) {
    validationError.value = 'Expiry date cannot be earlier than the effective date.'
    return
  }
  if (permittedPurposes.value.length === 0) {
    validationError.value = 'Select at least one permitted research purpose.'
    return
  }

  let parsedDuration: number | null = null
  if (maxDurationDays.value.trim() !== '') {
    const num = Number(maxDurationDays.value)
    if (!Number.isInteger(num) || num <= 0) {
      validationError.value = 'Maximum duration must be a positive whole number of days.'
      return
    }
    parsedDuration = num
  }

  emit('save', {
    consent_reference: consentReference.value.trim(),
    dataset_id: datasetId.value,
    effective_date: effectiveDate.value,
    expiry_date: expiryDate.value || null,
    status: status.value,
    max_duration_days: parsedDuration,
    requires_ethics_approval: requiresEthicsApproval.value,
    permitted_purposes: [...permittedPurposes.value],
    prohibited_purposes: [...prohibitedPurposes.value],
    restrictions_summary: restrictionsSummary.value.trim() || null,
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
      aria-labelledby="consent-modal-title"
      @click.self="!saving && emit('close')"
    >
      <div
        class="flex max-h-[90vh] w-full max-w-2xl flex-col rounded-lg border border-slate-200 bg-white shadow-xl"
      >
        <div class="flex items-start justify-between gap-4 border-b border-slate-200 px-6 py-4">
          <div>
            <h2 id="consent-modal-title" class="text-base font-semibold text-slate-900">
              {{ isEditMode ? 'Edit Synthetic Consent Record' : 'Add Synthetic Consent Record' }}
            </h2>
            <p class="mt-0.5 text-xs text-slate-500">
              Define structured purpose allowances, exclusions, duration limits, and validity dates.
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

        <form
          id="consent-record-form"
          class="flex-1 overflow-y-auto px-6 py-5 space-y-5"
          @submit.prevent="handleSubmit"
        >
          <AlertBanner v-if="validationError" variant="warning">
            {{ validationError }}
          </AlertBanner>
          <AlertBanner v-if="serverError" variant="error" title="Could not save consent record">
            {{ serverError }}
          </AlertBanner>

          <div class="grid gap-4 sm:grid-cols-2">
            <div>
              <label for="cr-ref" class="block text-sm font-medium text-slate-700">
                Consent reference <span class="text-rose-600">*</span>
              </label>
              <input
                id="cr-ref"
                v-model="consentReference"
                type="text"
                required
                placeholder="CONSENT-MCH-2026-002"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm font-meta text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="cr-status" class="block text-sm font-medium text-slate-700">
                Record status <span class="text-rose-600">*</span>
              </label>
              <select
                id="cr-status"
                v-model="status"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="active">Active</option>
                <option value="pending">Pending</option>
                <option value="suspended">Suspended</option>
                <option value="expired">Expired</option>
              </select>
            </div>

            <div class="sm:col-span-2">
              <label for="cr-dataset" class="block text-sm font-medium text-slate-700">
                Associated dataset <span class="text-rose-600">*</span>
              </label>
              <select
                id="cr-dataset"
                v-model="datasetId"
                required
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="" disabled>Select dataset</option>
                <option v-for="ds in datasets" :key="ds.id" :value="ds.id">
                  {{ ds.name }} ({{ ds.status }})
                </option>
              </select>
            </div>

            <div>
              <label for="cr-effective" class="block text-sm font-medium text-slate-700">
                Effective date <span class="text-rose-600">*</span>
              </label>
              <input
                id="cr-effective"
                v-model="effectiveDate"
                type="date"
                required
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="cr-expiry" class="block text-sm font-medium text-slate-700">
                Expiry date (optional)
              </label>
              <input
                id="cr-expiry"
                v-model="expiryDate"
                type="date"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="cr-max-days" class="block text-sm font-medium text-slate-700">
                Max access duration (days)
              </label>
              <input
                id="cr-max-days"
                v-model="maxDurationDays"
                type="number"
                min="1"
                max="730"
                placeholder="No limit"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div class="flex items-end pb-1.5">
              <label class="flex items-center gap-2.5 text-sm text-slate-700 cursor-pointer">
                <input
                  v-model="requiresEthicsApproval"
                  type="checkbox"
                  class="h-4 w-4 rounded border-slate-300 text-brand-700 focus:ring-brand-700"
                />
                <span>Requires IRB / ethics approval reference</span>
              </label>
            </div>

            <!-- Permitted Purposes -->
            <div class="sm:col-span-2">
              <fieldset>
                <legend class="block text-sm font-medium text-slate-700">
                  Permitted purposes <span class="text-rose-600">*</span>
                </legend>
                <p class="mt-0.5 text-xs text-slate-500">
                  Evaluated by Policy Rule <span class="font-meta">C6_CONSENT_PURPOSE</span>.
                </p>
                <div class="mt-2 grid gap-2 sm:grid-cols-2">
                  <label
                    v-for="purpose in purposes"
                    :key="`perm-${purpose.code}`"
                    :class="[
                      'flex items-start gap-2 rounded-md border p-2.5 text-xs cursor-pointer',
                      permittedPurposes.includes(purpose.code)
                        ? 'border-emerald-600 bg-emerald-50/50'
                        : 'border-slate-200 bg-white hover:bg-slate-50',
                    ]"
                  >
                    <input
                      type="checkbox"
                      :checked="permittedPurposes.includes(purpose.code)"
                      class="mt-0.5 h-4 w-4 rounded border-slate-300 text-brand-700"
                      @change="togglePermitted(purpose.code)"
                    />
                    <span>
                      <span class="block font-medium text-slate-900">{{ purpose.label }}</span>
                      <span class="block font-meta text-[11px] text-slate-500">{{ purpose.code }}</span>
                    </span>
                  </label>
                </div>
              </fieldset>
            </div>

            <!-- Prohibited Purposes -->
            <div class="sm:col-span-2">
              <fieldset>
                <legend class="block text-sm font-medium text-slate-700">
                  Explicitly prohibited purposes (optional)
                </legend>
                <div class="mt-2 grid gap-2 sm:grid-cols-2">
                  <label
                    v-for="purpose in purposes"
                    :key="`prohib-${purpose.code}`"
                    :class="[
                      'flex items-start gap-2 rounded-md border p-2 text-xs cursor-pointer',
                      prohibitedPurposes.includes(purpose.code)
                        ? 'border-rose-500 bg-rose-50/50'
                        : 'border-slate-200 bg-white hover:bg-slate-50',
                    ]"
                  >
                    <input
                      type="checkbox"
                      :checked="prohibitedPurposes.includes(purpose.code)"
                      class="mt-0.5 h-4 w-4 rounded border-slate-300 text-rose-700"
                      @change="toggleProhibited(purpose.code)"
                    />
                    <span class="font-medium text-slate-800">{{ purpose.label }}</span>
                  </label>
                </div>
              </fieldset>
            </div>

            <div class="sm:col-span-2">
              <label for="cr-restrictions" class="block text-sm font-medium text-slate-700">
                Restrictions &amp; conditions summary
              </label>
              <textarea
                id="cr-restrictions"
                v-model="restrictionsSummary"
                rows="2"
                placeholder="e.g., Synthetic community consent protocol: aggregate reporting only, no commercial reuse, no re-identification."
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>
          </div>

          <div class="flex items-start gap-2 rounded-md border border-slate-200 bg-slate-50 p-3 text-xs text-slate-600">
            <ShieldAlert class="h-4 w-4 text-amber-600 shrink-0 mt-0.5" aria-hidden="true" />
            <span>
              Synthetic demonstration consent record only. Do not include individual patient names or real consent identifiers.
            </span>
          </div>
        </form>

        <div class="flex items-center justify-end gap-2.5 border-t border-slate-200 bg-slate-50 px-6 py-3.5 rounded-b-lg">
          <AppButton variant="secondary" size="sm" :disabled="saving" @click="emit('close')">
            Cancel
          </AppButton>
          <AppButton
            type="submit"
            form="consent-record-form"
            variant="primary"
            size="sm"
            :loading="saving"
          >
            {{ isEditMode ? 'Save Consent Changes' : 'Create Consent Record' }}
          </AppButton>
        </div>
      </div>
    </div>
  </Teleport>
</template>

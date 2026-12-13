<script setup lang="ts">
import { ref, watch } from 'vue'
import ConfirmModal from '@/components/ui/ConfirmModal.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import type { ConsentRecordRow } from '@/types/database'

const props = withDefaults(
  defineProps<{
    open: boolean
    consent: ConsentRecordRow | null
    datasetName?: string
    saving?: boolean
    serverError?: string | null
  }>(),
  {
    datasetName: '',
    saving: false,
    serverError: null,
  },
)

const emit = defineEmits<{
  close: []
  confirm: [payload: { withdrawalStatus: 'withdrawn' | 'partially_withdrawn'; reason: string }]
}>()

const withdrawalStatus = ref<'withdrawn' | 'partially_withdrawn'>('withdrawn')
const reason = ref('')
const validationError = ref<string | null>(null)

watch(
  () => props.open,
  (isOpen) => {
    if (isOpen) {
      withdrawalStatus.value = 'withdrawn'
      reason.value = ''
      validationError.value = null
    }
  },
)

function handleConfirm() {
  validationError.value = null
  if (reason.value.trim().length < 5) {
    validationError.value = 'Provide a clear withdrawal reason (at least 5 characters) for the audit record.'
    return
  }

  emit('confirm', {
    withdrawalStatus: withdrawalStatus.value,
    reason: reason.value.trim(),
  })
}
</script>

<template>
  <ConfirmModal
    :open="open"
    title="Record Consent Withdrawal"
    :description="
      consent
        ? `Update withdrawal status for ${consent.consent_reference}${datasetName ? ` (${datasetName})` : ''}.`
        : undefined
    "
    confirm-label="Record Withdrawal"
    confirm-variant="danger"
    :loading="saving"
    @close="emit('close')"
    @confirm="handleConfirm"
  >
    <div class="space-y-4">
      <AlertBanner variant="warning" title="Immediate Policy Engine Impact">
        Marking this consent as <strong>Withdrawn</strong> (or <strong>Partially Withdrawn</strong>)
        causes live policy evaluations (<span class="font-meta">C5_CONSENT_ACTIVE</span>) to exclude
        this record immediately—even for previously approved access requests.
      </AlertBanner>

      <AlertBanner v-if="validationError" variant="warning">
        {{ validationError }}
      </AlertBanner>
      <AlertBanner v-if="serverError" variant="error">
        {{ serverError }}
      </AlertBanner>

      <div>
        <label for="wd-status" class="block text-sm font-medium text-slate-700">
          Withdrawal status
        </label>
        <select
          id="wd-status"
          v-model="withdrawalStatus"
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
        >
          <option value="withdrawn">Withdrawn (Full consent revocation)</option>
          <option value="partially_withdrawn">Partially Withdrawn (Suspended pending review)</option>
        </select>
      </div>

      <div>
        <label for="wd-reason" class="block text-sm font-medium text-slate-700">
          Withdrawal reason <span class="text-rose-600">*</span>
        </label>
        <textarea
          id="wd-reason"
          v-model="reason"
          rows="3"
          required
          placeholder="e.g., Community advisory panel revoked secondary research consent under protocol update."
          class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
        />
      </div>
    </div>
  </ConfirmModal>
</template>

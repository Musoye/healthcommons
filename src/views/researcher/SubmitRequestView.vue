<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { ArrowLeft, Database, FileCheck2, Send, ShieldAlert } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import { useToast } from '@/composables/useToast'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import { getDatasetById, listResearchPurposes } from '@/services/datasets.service'
import { getDatasetConsentSummary } from '@/services/consents.service'
import { submitAccessRequest } from '@/services/requests.service'
import type {
  DatasetConsentSummary,
  DatasetRow,
  ResearchPurposeRow,
} from '@/types/database'

const route = useRoute()
const router = useRouter()
const toast = useToast()

const dataset = ref<DatasetRow | null>(null)
const purposes = ref<ResearchPurposeRow[]>([])
const consentSummary = ref<DatasetConsentSummary | null>(null)
const loading = ref(true)
const loadError = ref<string | null>(null)

// Form state
const projectTitle = ref('')
const projectSummary = ref('')
const intendedPurpose = ref('')
const purposeJustification = ref('')
const requestedDataScope = ref('')
const durationDays = ref('90')
const ethicsApprovalRef = ref('')
const submitting = ref(false)
const formError = ref<string | null>(null)

const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const advisoryConflicts = computed<string[]>(() => {
  const warnings: string[] = []
  if (!dataset.value) return warnings

  if (
    intendedPurpose.value &&
    !dataset.value.permitted_purposes.includes(intendedPurpose.value)
  ) {
    warnings.push(
      `Selected purpose '${intendedPurpose.value}' is not listed among this dataset's permitted purposes (will fail Policy Rule C4_PURPOSE_ALLOWED).`,
    )
  }

  if (consentSummary.value) {
    if (!consentSummary.value.has_active_consent) {
      warnings.push(
        'This dataset has no active, un-withdrawn consent record (will fail Policy Rule C5_CONSENT_ACTIVE).',
      )
    } else if (
      intendedPurpose.value &&
      !consentSummary.value.covered_purposes.includes(intendedPurpose.value)
    ) {
      warnings.push(
        `Active consent records do not cover purpose '${intendedPurpose.value}' (will fail Policy Rule C6_CONSENT_PURPOSE).`,
      )
    }

    const parsedDuration = Number(durationDays.value)
    if (
      consentSummary.value.max_duration_days &&
      Number.isFinite(parsedDuration) &&
      parsedDuration > consentSummary.value.max_duration_days
    ) {
      warnings.push(
        `Requested duration (${parsedDuration} days) exceeds the consent cap of ${consentSummary.value.max_duration_days} days (will fail Policy Rule C7_DURATION_LIMIT).`,
      )
    }
  }

  const requiresEthics =
    dataset.value.sensitivity_level === 'high' ||
    dataset.value.sensitivity_level === 'restricted' ||
    Boolean(consentSummary.value?.requires_ethics_approval)

  if (requiresEthics && ethicsApprovalRef.value.trim().length < 3) {
    warnings.push(
      'This dataset or its consent protocol requires a valid IRB / ethics approval reference (Policy Rule C8_SENSITIVITY_GUARD).',
    )
  }

  return warnings
})

async function loadContext() {
  const datasetId = String(route.params.id ?? '')
  if (!datasetId) {
    loading.value = false
    return
  }

  loading.value = true
  loadError.value = null
  try {
    const [ds, purposeRows] = await Promise.all([
      getDatasetById(datasetId),
      listResearchPurposes(),
    ])
    dataset.value = ds
    purposes.value = purposeRows

    if (ds) {
      intendedPurpose.value = ds.permitted_purposes[0] ?? purposeRows[0]?.code ?? ''
      try {
        consentSummary.value = await getDatasetConsentSummary(ds.id)
      } catch {
        consentSummary.value = null
      }
    }
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load dataset context.'
  } finally {
    loading.value = false
  }
}

async function handleSubmit() {
  if (!dataset.value) return
  formError.value = null

  if (projectTitle.value.trim().length < 5) {
    formError.value = 'Project title must be at least 5 characters.'
    return
  }
  if (projectSummary.value.trim().length < 20) {
    formError.value = 'Provide a project summary of at least 20 characters.'
    return
  }
  if (!intendedPurpose.value) {
    formError.value = 'Select an intended research purpose.'
    return
  }
  if (purposeJustification.value.trim().length < 20) {
    formError.value = 'Explain why this dataset is needed for your purpose (at least 20 characters).'
    return
  }
  if (requestedDataScope.value.trim().length < 10) {
    formError.value = 'Describe the requested information / variables (at least 10 characters).'
    return
  }

  const parsedDays = Number(durationDays.value)
  if (!Number.isInteger(parsedDays) || parsedDays < 1 || parsedDays > 730) {
    formError.value = 'Expected duration must be a whole number between 1 and 730 days.'
    return
  }

  submitting.value = true
  try {
    const created = await submitAccessRequest({
      datasetId: dataset.value.id,
      projectTitle: projectTitle.value,
      projectSummary: projectSummary.value,
      intendedPurpose: intendedPurpose.value,
      purposeJustification: purposeJustification.value,
      requestedDataScope: requestedDataScope.value,
      durationDays: parsedDays,
      ethicsApprovalRef: ethicsApprovalRef.value || null,
    })

    toast.success(
      'Access request submitted',
      `"${created.project_title}" is now pending governance review.`,
    )
    await router.push(`/requests/${created.id}`)
  } catch (err) {
    formError.value = err instanceof Error ? err.message : 'Failed to submit access request.'
  } finally {
    submitting.value = false
  }
}

onMounted(() => {
  void loadContext()
})
</script>

<template>
  <div class="space-y-6">
    <div>
      <RouterLink
        :to="dataset ? `/datasets/${dataset.id}` : '/datasets'"
        class="inline-flex items-center gap-1.5 text-sm font-medium text-slate-600 hover:text-slate-900"
      >
        <ArrowLeft class="h-4 w-4" aria-hidden="true" />
        Back to {{ dataset ? 'Dataset Detail' : 'Dataset Catalogue' }}
      </RouterLink>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Error loading dataset">
      {{ loadError }}
    </AlertBanner>

    <div v-if="loading" class="rounded-lg border border-slate-200 bg-white p-6 space-y-4">
      <div class="h-6 w-1/2 animate-pulse rounded bg-slate-200" />
      <div class="h-4 w-full animate-pulse rounded bg-slate-100" />
    </div>

    <EmptyState
      v-else-if="!dataset"
      :icon="Database"
      title="Dataset unavailable for request"
      description="This dataset is either inactive or outside your organisation boundary."
    >
      <template #action>
        <RouterLink to="/datasets">
          <AppButton variant="secondary" size="sm">Return to Catalogue</AppButton>
        </RouterLink>
      </template>
    </EmptyState>

    <div v-else class="grid gap-6 lg:grid-cols-3">
      <!-- Request Form -->
      <div class="lg:col-span-2 space-y-5">
        <div>
          <h2 class="text-xl font-semibold text-slate-900">Submit Research Access Request</h2>
          <p class="mt-1 text-sm text-slate-600">
            Specify your research project, intended purpose, requested scope, and duration for
            governance review and <span class="font-meta">cpbac-v1.0.0</span> policy evaluation.
          </p>
        </div>

        <AlertBanner v-if="formError" variant="error" title="Unable to submit request">
          {{ formError }}
        </AlertBanner>

        <AlertBanner
          v-if="advisoryConflicts.length > 0"
          variant="warning"
          title="Policy Pre-Submission Advisory"
        >
          <p class="mb-1.5">
            You may still submit this request for formal governance review, but the following policy
            conflicts are anticipated:
          </p>
          <ul class="list-disc pl-4 space-y-1 text-xs">
            <li v-for="warning in advisoryConflicts" :key="warning">{{ warning }}</li>
          </ul>
        </AlertBanner>

        <form
          class="rounded-lg border border-slate-200 bg-white p-6 space-y-5"
          novalidate
          @submit.prevent="handleSubmit"
        >
          <div>
            <label for="req-title" class="block text-sm font-medium text-slate-700">
              Research project title <span class="text-rose-600">*</span>
            </label>
            <input
              id="req-title"
              v-model="projectTitle"
              type="text"
              required
              placeholder="e.g., Antenatal Follow-Up Continuity Across Community Clinics"
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>

          <div>
            <label for="req-summary" class="block text-sm font-medium text-slate-700">
              Research project summary <span class="text-rose-600">*</span>
            </label>
            <textarea
              id="req-summary"
              v-model="projectSummary"
              rows="3"
              required
              placeholder="Summarise study objectives, methodology, and public-interest value (minimum 20 characters)."
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>

          <div class="grid gap-4 sm:grid-cols-2">
            <div class="sm:col-span-2">
              <label for="req-purpose" class="block text-sm font-medium text-slate-700">
                Intended research purpose (controlled vocabulary) <span class="text-rose-600">*</span>
              </label>
              <select
                id="req-purpose"
                v-model="intendedPurpose"
                required
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              >
                <option value="" disabled>Select intended purpose</option>
                <option v-for="purpose in purposes" :key="purpose.code" :value="purpose.code">
                  {{ purpose.label }} ({{ purpose.code }})
                </option>
              </select>
              <p v-if="intendedPurpose && purposeMap.get(intendedPurpose)" class="mt-1 text-xs text-slate-500">
                {{ purposeMap.get(intendedPurpose)?.description }}
              </p>
            </div>

            <div>
              <label for="req-duration" class="block text-sm font-medium text-slate-700">
                Expected access duration (days) <span class="text-rose-600">*</span>
              </label>
              <input
                id="req-duration"
                v-model="durationDays"
                type="number"
                min="1"
                max="730"
                required
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
              />
            </div>

            <div>
              <label for="req-ethics" class="block text-sm font-medium text-slate-700">
                IRB / Ethics approval reference
                <span
                  v-if="
                    dataset.sensitivity_level === 'high' ||
                    dataset.sensitivity_level === 'restricted' ||
                    consentSummary?.requires_ethics_approval
                  "
                  class="text-amber-700 font-normal text-xs"
                >
                  (required by policy)
                </span>
              </label>
              <input
                id="req-ethics"
                v-model="ethicsApprovalRef"
                type="text"
                placeholder="e.g., IRB-2026-042"
                class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm font-meta text-slate-900 focus:border-brand-700"
              />
            </div>
          </div>

          <div>
            <label for="req-justification" class="block text-sm font-medium text-slate-700">
              Purpose justification <span class="text-rose-600">*</span>
            </label>
            <textarea
              id="req-justification"
              v-model="purposeJustification"
              rows="3"
              required
              placeholder="Explain why this specific dataset is necessary and how your work respects the dataset's consent conditions."
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>

          <div>
            <label for="req-scope" class="block text-sm font-medium text-slate-700">
              Requested information &amp; data scope <span class="text-rose-600">*</span>
            </label>
            <textarea
              id="req-scope"
              v-model="requestedDataScope"
              rows="2"
              required
              placeholder="Describe the aggregate indicators, timeframe, or synthetic variables requested."
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>

          <div class="flex items-center justify-end gap-3 border-t border-slate-100 pt-4">
            <RouterLink :to="`/datasets/${dataset.id}`">
              <AppButton variant="secondary" :disabled="submitting">Cancel</AppButton>
            </RouterLink>
            <AppButton type="submit" variant="primary" :loading="submitting">
              <Send class="h-4 w-4" aria-hidden="true" />
              Submit Access Request
            </AppButton>
          </div>
        </form>
      </div>

      <!-- Governance Context Sidebar -->
      <aside class="space-y-4">
        <div class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
          <div class="flex items-center justify-between gap-2">
            <span class="text-xs font-semibold uppercase tracking-wide text-slate-500">
              Target Dataset
            </span>
            <StatusBadge :status="dataset.sensitivity_level" />
          </div>
          <h3 class="text-base font-semibold text-slate-900">{{ dataset.name }}</h3>
          <p class="text-xs text-slate-500">Owner: {{ dataset.data_owner }}</p>

          <div class="border-t border-slate-100 pt-3">
            <p class="text-xs font-semibold text-slate-700">Permitted Dataset Purposes</p>
            <div class="mt-1.5 flex flex-wrap gap-1">
              <span
                v-for="code in dataset.permitted_purposes"
                :key="code"
                class="rounded bg-slate-100 px-2 py-0.5 text-[11px] font-medium text-slate-700"
              >
                {{ purposeMap.get(code)?.label ?? code }}
              </span>
            </div>
          </div>
        </div>

        <div v-if="consentSummary" class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
          <div class="flex items-center justify-between gap-2">
            <div class="flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-slate-600">
              <FileCheck2 class="h-4 w-4 text-brand-700" aria-hidden="true" />
              <span>Active Consent Rules</span>
            </div>
            <StatusBadge
              :status="consentSummary.has_active_consent ? 'active' : 'withdrawn'"
              :label="consentSummary.has_active_consent ? 'Active' : 'None'"
            />
          </div>

          <dl class="space-y-2 text-xs text-slate-600">
            <div class="flex justify-between gap-2">
              <dt>Max duration:</dt>
              <dd class="font-medium text-slate-900">
                {{
                  consentSummary.max_duration_days
                    ? formatDurationDays(consentSummary.max_duration_days)
                    : 'No cap'
                }}
              </dd>
            </div>
            <div class="flex justify-between gap-2">
              <dt>Earliest expiry:</dt>
              <dd class="font-medium text-slate-900">
                {{
                  consentSummary.earliest_expiry_date
                    ? formatDate(consentSummary.earliest_expiry_date)
                    : 'None'
                }}
              </dd>
            </div>
            <div class="flex justify-between gap-2">
              <dt>Ethics ref required:</dt>
              <dd class="font-medium text-slate-900">
                {{ consentSummary.requires_ethics_approval ? 'Yes' : 'Based on sensitivity' }}
              </dd>
            </div>
          </dl>
        </div>

        <div class="rounded-lg border border-slate-200 bg-slate-50 p-4 text-xs text-slate-600 flex items-start gap-2">
          <ShieldAlert class="h-4 w-4 text-brand-700 shrink-0 mt-0.5" aria-hidden="true" />
          <span>
            Every submission is written through an audited PostgreSQL RPC and starts in
            <strong>Pending</strong> status for governance review.
          </span>
        </div>
      </aside>
    </div>
  </div>
</template>

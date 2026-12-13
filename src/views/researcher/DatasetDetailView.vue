<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { ArrowLeft, Database, FileCheck2, FileText, ShieldCheck } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import {
  getDatasetById,
  listHealthDomains,
  listResearchPurposes,
} from '@/services/datasets.service'
import { getDatasetConsentSummary } from '@/services/consents.service'
import type {
  DatasetConsentSummary,
  DatasetRow,
  HealthDomainRow,
  ResearchPurposeRow,
} from '@/types/database'

const route = useRoute()

const dataset = ref<DatasetRow | null>(null)
const domains = ref<HealthDomainRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const consentSummary = ref<DatasetConsentSummary | null>(null)
const consentSummaryError = ref<string | null>(null)
const loading = ref(true)
const loadError = ref<string | null>(null)

const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const domainName = computed(() => {
  if (!dataset.value) return ''
  return (
    domains.value.find((d) => d.id === dataset.value?.health_domain_id)?.name ??
    'Health Domain'
  )
})

const permittedPurposeDetails = computed(() => {
  if (!dataset.value) return []
  return dataset.value.permitted_purposes.map((code) => ({
    code,
    label: purposeMap.value.get(code)?.label ?? code,
    description: purposeMap.value.get(code)?.description ?? '',
  }))
})

const requiresEthicsHint = computed(
  () =>
    dataset.value?.sensitivity_level === 'high' ||
    dataset.value?.sensitivity_level === 'restricted' ||
    Boolean(consentSummary.value?.requires_ethics_approval),
)

async function loadDetail() {
  const id = String(route.params.id ?? '')
  if (!id) {
    loading.value = false
    return
  }

  loading.value = true
  loadError.value = null
  consentSummaryError.value = null

  try {
    const [row, domainRows, purposeRows] = await Promise.all([
      getDatasetById(id),
      listHealthDomains(),
      listResearchPurposes(),
    ])
    dataset.value = row
    domains.value = domainRows
    purposes.value = purposeRows

    if (row) {
      try {
        consentSummary.value = await getDatasetConsentSummary(row.id)
      } catch (summaryErr) {
        consentSummaryError.value =
          summaryErr instanceof Error
            ? summaryErr.message
            : 'Unable to load active consent summary.'
      }
    }
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load dataset details.'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  void loadDetail()
})
</script>

<template>
  <div class="space-y-6">
    <div>
      <RouterLink
        to="/datasets"
        class="inline-flex items-center gap-1.5 text-sm font-medium text-slate-600 hover:text-slate-900"
      >
        <ArrowLeft class="h-4 w-4" aria-hidden="true" />
        Back to Dataset Catalogue
      </RouterLink>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Error loading dataset">
      {{ loadError }}
    </AlertBanner>

    <div v-if="loading" class="rounded-lg border border-slate-200 bg-white p-6 space-y-4">
      <div class="h-6 w-1/2 animate-pulse rounded bg-slate-200" />
      <div class="h-4 w-full animate-pulse rounded bg-slate-100" />
      <div class="h-4 w-4/5 animate-pulse rounded bg-slate-100" />
    </div>

    <EmptyState
      v-else-if="!dataset"
      :icon="Database"
      title="Dataset not found or unavailable"
      description="This dataset may be in draft, suspended, or outside your organisation boundary."
    >
      <template #action>
        <RouterLink to="/datasets">
          <AppButton variant="secondary" size="sm">Return to Catalogue</AppButton>
        </RouterLink>
      </template>
    </EmptyState>

    <template v-else>
      <!-- Header card -->
      <section class="rounded-lg border border-slate-200 bg-white p-6">
        <div class="flex flex-wrap items-start justify-between gap-4">
          <div class="space-y-2">
            <div class="flex flex-wrap items-center gap-2">
              <span class="text-xs font-semibold uppercase tracking-wide text-brand-700">
                {{ domainName }}
              </span>
              <StatusBadge :status="dataset.status" />
              <StatusBadge :status="dataset.sensitivity_level" />
            </div>
            <h2 class="text-2xl font-semibold text-slate-900">{{ dataset.name }}</h2>
            <p class="text-sm text-slate-600">
              Stewarded by <strong class="font-medium text-slate-800">{{ dataset.data_owner }}</strong>
              · Last updated {{ formatDate(dataset.updated_at) }}
            </p>
          </div>

          <RouterLink :to="`/datasets/${dataset.id}/request`">
            <AppButton variant="primary">
              <FileText class="h-4 w-4" aria-hidden="true" />
              Request Access
            </AppButton>
          </RouterLink>
        </div>

        <p class="mt-5 border-t border-slate-100 pt-5 text-sm/relaxed text-slate-700">
          {{ dataset.description }}
        </p>
      </section>

      <AlertBanner
        v-if="requiresEthicsHint"
        variant="warning"
        title="Ethics Approval Reference Required (Policy Rule C8)"
      >
        Either this dataset's sensitivity tier (<strong>{{ dataset.sensitivity_level }}</strong>) or
        its active consent protocol requires a valid IRB / ethics approval reference in your access
        request.
      </AlertBanner>

      <div class="grid gap-6 lg:grid-cols-2">
        <!-- Permitted purposes -->
        <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
          <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
            <ShieldCheck class="h-4 w-4 text-brand-700" aria-hidden="true" />
            <span>Permitted Research Purposes</span>
          </div>
          <p class="text-xs text-slate-500">
            Requests for purposes outside this list will be automatically flagged by the policy engine.
          </p>
          <ul class="divide-y divide-slate-100">
            <li
              v-for="item in permittedPurposeDetails"
              :key="item.code"
              class="py-2.5 first:pt-1 last:pb-0"
            >
              <div class="flex items-center justify-between gap-2">
                <span class="text-sm font-medium text-slate-900">{{ item.label }}</span>
                <span class="font-meta text-[11px] text-slate-500">{{ item.code }}</span>
              </div>
              <p v-if="item.description" class="mt-0.5 text-xs text-slate-600">
                {{ item.description }}
              </p>
            </li>
          </ul>
        </section>

        <!-- Consent requirements & live safe summary -->
        <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
          <div class="flex items-center justify-between gap-2">
            <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
              <FileCheck2 class="h-4 w-4 text-brand-700" aria-hidden="true" />
              <span>Live Consent Availability</span>
            </div>
            <StatusBadge
              v-if="consentSummary"
              :status="consentSummary.has_active_consent ? 'active' : 'withdrawn'"
              :label="
                consentSummary.has_active_consent
                  ? `${consentSummary.active_consent_count} Active Consent${consentSummary.active_consent_count > 1 ? 's' : ''}`
                  : 'No Active Consent'
              "
            />
          </div>

          <AlertBanner v-if="consentSummaryError" variant="warning">
            {{ consentSummaryError }}
          </AlertBanner>

          <AlertBanner
            v-else-if="consentSummary && !consentSummary.has_active_consent"
            variant="error"
            title="Approval Currently Blocked by Consent Policy"
          >
            This dataset does not currently have an active, un-withdrawn consent record. You may
            still inspect metadata, but requests will fail Policy Rule
            <span class="font-meta">C5_CONSENT_ACTIVE</span> until consent is active.
          </AlertBanner>

          <dl
            v-else-if="consentSummary"
            class="grid gap-3 rounded-md border border-slate-100 bg-slate-50 p-3.5 text-xs sm:grid-cols-2"
          >
            <div>
              <dt class="font-medium text-slate-500">Maximum Access Duration</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">
                {{
                  consentSummary.max_duration_days
                    ? formatDurationDays(consentSummary.max_duration_days)
                    : 'No fixed duration cap'
                }}
              </dd>
            </div>
            <div>
              <dt class="font-medium text-slate-500">Earliest Consent Expiry</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">
                {{
                  consentSummary.earliest_expiry_date
                    ? formatDate(consentSummary.earliest_expiry_date)
                    : 'No scheduled expiry'
                }}
              </dd>
            </div>
            <div class="sm:col-span-2">
              <dt class="font-medium text-slate-500">Consent-Covered Purposes</dt>
              <dd class="mt-1.5 flex flex-wrap gap-1.5">
                <span
                  v-for="code in consentSummary.covered_purposes"
                  :key="code"
                  class="rounded bg-emerald-50 border border-emerald-200 px-2 py-0.5 text-[11px] font-medium text-emerald-800"
                >
                  {{ purposeMap.get(code)?.label ?? code }}
                </span>
              </dd>
            </div>
          </dl>

          <div class="border-t border-slate-100 pt-3">
            <h3 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
              Dataset Governance Notes
            </h3>
            <p class="mt-1.5 text-sm/relaxed text-slate-700">{{ dataset.consent_requirements }}</p>
          </div>
        </section>
      </div>
    </template>
  </div>
</template>

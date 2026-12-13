<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import {
  ArrowRight,
  ClipboardCheck,
  Database,
  FileCheck2,
  History,
  RefreshCw,
} from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import { useAuth } from '@/composables/useAuth'
import { isConsentCurrentlyValid } from '@/lib/consentFilters'
import { computeRequestStats, getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate } from '@/lib/formatters'
import { listAccessRequests } from '@/services/requests.service'
import { listDatasets } from '@/services/datasets.service'
import { listConsentRecords } from '@/services/consents.service'
import { listLatestEvaluationsByRequest } from '@/services/governance.service'
import { listOrganisationMembers } from '@/services/users.service'
import type {
  AccessRequestRow,
  ConsentRecordRow,
  DatasetRow,
  PolicyEvaluationRow,
  ProfileRow,
} from '@/types/database'
import type { TableColumn } from '@/types/ui'

const { profile } = useAuth()

const requests = ref<AccessRequestRow[]>([])
const datasets = ref<DatasetRow[]>([])
const consents = ref<ConsentRecordRow[]>([])
const members = ref<ProfileRow[]>([])
const latestEvaluations = ref<Map<string, PolicyEvaluationRow>>(new Map())
const loading = ref(true)
const loadError = ref<string | null>(null)

const datasetNamesById = computed(() => new Map(datasets.value.map((d) => [d.id, d.name])))
const memberNamesById = computed(() => new Map(members.value.map((m) => [m.id, m.full_name])))

const requestStats = computed(() => computeRequestStats(requests.value))

const activeDatasetIdsWithValidConsent = computed(() => {
  const validSet = new Set<string>()
  for (const consent of consents.value) {
    if (isConsentCurrentlyValid(consent)) {
      validSet.add(consent.dataset_id)
    }
  }
  return validSet
})

const activeDatasetsWithoutConsent = computed(() =>
  datasets.value.filter(
    (d) => d.status === 'active' && !activeDatasetIdsWithValidConsent.value.has(d.id),
  ),
)

const approvedRequestsAffectedByConsentGap = computed(() =>
  requests.value.filter(
    (r) =>
      getEffectiveRequestStatus(r) === 'approved' &&
      !activeDatasetIdsWithValidConsent.value.has(r.dataset_id),
  ),
)

const withdrawnConsentCount = computed(
  () => consents.value.filter((c) => c.withdrawal_status !== 'not_withdrawn').length,
)

const openQueueRequests = computed(() =>
  requests.value
    .filter((r) => r.status === 'pending' || r.status === 'under_review')
    .slice(0, 6),
)

const queueColumns: TableColumn<AccessRequestRow>[] = [
  { key: 'project_title', label: 'Request & Dataset' },
  { key: 'requester_id', label: 'Requester' },
  { key: 'intended_purpose', label: 'Purpose' },
  { key: 'policy', label: 'Policy Check' },
  { key: 'status', label: 'Status' },
  { key: 'actions', label: '', align: 'right' },
]

async function loadDashboard() {
  loading.value = true
  loadError.value = null
  try {
    const [reqRows, dsRows, consentRows, memberRows, evalMap] = await Promise.all([
      listAccessRequests(),
      listDatasets(),
      listConsentRecords(),
      listOrganisationMembers(),
      listLatestEvaluationsByRequest(),
    ])
    requests.value = reqRows
    datasets.value = dsRows
    consents.value = consentRows
    members.value = memberRows
    latestEvaluations.value = evalMap
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load governance dashboard.'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  void loadDashboard()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">
          Governance Dashboard
        </h2>
        <p class="mt-1 text-sm text-slate-600">
          Signed in as <strong class="font-medium text-slate-800">{{ profile?.full_name }}</strong>.
          Monitor incoming research access requests, live consent coverage, and policy enforcement.
        </p>
      </div>
      <div class="flex items-center gap-2">
        <AppButton variant="secondary" size="sm" :loading="loading" @click="loadDashboard">
          <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
          Refresh
        </AppButton>
        <RouterLink to="/governance/requests">
          <AppButton variant="primary" size="sm">
            <ClipboardCheck class="h-3.5 w-3.5" aria-hidden="true" />
            Open Review Queue
          </AppButton>
        </RouterLink>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load governance metrics">
      {{ loadError }}
    </AlertBanner>

    <!-- Actionable governance alerts -->
    <AlertBanner
      v-if="approvedRequestsAffectedByConsentGap.length > 0"
      variant="error"
      title="Approved Requests Impacted by Consent Withdrawal or Expiry"
    >
      {{ approvedRequestsAffectedByConsentGap.length }} approved access request(s) target datasets
      that no longer have an active, un-withdrawn consent record. Live access verification
      (<span class="font-meta">cpbac-v1.0.0</span>) automatically denies access until consent is
      restored or the request is formally revoked.
    </AlertBanner>

    <AlertBanner
      v-if="activeDatasetsWithoutConsent.length > 0"
      variant="warning"
      title="Active Datasets Without Effective Consent"
    >
      {{ activeDatasetsWithoutConsent.length }} active dataset(s) ({{
        activeDatasetsWithoutConsent.map((d) => d.name).join(', ')
      }}) currently lack an active, un-withdrawn consent record.
    </AlertBanner>

    <!-- KPI strip -->
    <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Awaiting Governance Review</p>
        <p class="mt-1 text-2xl font-semibold text-amber-700 font-meta">
          {{ requestStats.pending + requestStats.underReview }}
        </p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Currently Approved Access</p>
        <p class="mt-1 text-2xl font-semibold text-emerald-700 font-meta">
          {{ requestStats.approved }}
        </p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Active Datasets</p>
        <p class="mt-1 text-2xl font-semibold text-slate-900 font-meta">
          {{ datasets.filter((d) => d.status === 'active').length }}
        </p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Withdrawn / Partial Consents</p>
        <p class="mt-1 text-2xl font-semibold text-rose-700 font-meta">
          {{ withdrawnConsentCount }}
        </p>
      </div>
    </div>

    <!-- Pending Review Queue Preview -->
    <section class="space-y-3">
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <ClipboardCheck class="h-4 w-4 text-brand-700" aria-hidden="true" />
          <h3 class="text-sm font-semibold text-slate-900">Requests Requiring Review</h3>
        </div>
        <RouterLink
          to="/governance/requests"
          class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
        >
          View full queue
          <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
        </RouterLink>
      </div>

      <DataTable
        :columns="queueColumns"
        :rows="openQueueRequests"
        :loading="loading"
        empty-title="Review queue is clear"
        empty-description="No pending or under-review research access requests require immediate attention."
      >
        <template #cell-project_title="{ row }">
          <p class="font-medium text-slate-900">{{ row.project_title }}</p>
          <p class="mt-0.5 text-xs text-slate-500">
            {{ datasetNamesById.get(row.dataset_id) ?? 'Dataset' }} · Submitted
            {{ formatDate(row.created_at) }}
          </p>
        </template>

        <template #cell-requester_id="{ row }">
          <span class="text-xs text-slate-700">
            {{ memberNamesById.get(row.requester_id) ?? 'Researcher' }}
          </span>
        </template>

        <template #cell-intended_purpose="{ row }">
          <span class="font-meta text-xs text-slate-700">{{ row.intended_purpose }}</span>
        </template>

        <template #cell-policy="{ row }">
          <StatusBadge
            v-if="latestEvaluations.get(row.id)"
            :status="latestEvaluations.get(row.id)!.decision"
            mono
          />
          <span v-else class="text-xs text-slate-400">Not evaluated</span>
        </template>

        <template #cell-status="{ row }">
          <StatusBadge :status="getEffectiveRequestStatus(row)" />
        </template>

        <template #cell-actions="{ row }">
          <RouterLink
            :to="`/governance/requests/${row.id}`"
            class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
          >
            Review
            <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
          </RouterLink>
        </template>
      </DataTable>
    </section>

    <!-- Quick Navigation Links -->
    <section class="grid gap-3 sm:grid-cols-3">
      <RouterLink
        to="/governance/datasets"
        class="rounded-lg border border-slate-200 bg-white p-4 hover:border-slate-300 transition-colors"
      >
        <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
          <Database class="h-4 w-4 text-brand-700" aria-hidden="true" />
          <span>Dataset Registry</span>
        </div>
        <p class="mt-1 text-xs text-slate-600">
          Steward metadata, sensitivity tiers, and permitted research purposes.
        </p>
      </RouterLink>

      <RouterLink
        to="/governance/consents"
        class="rounded-lg border border-slate-200 bg-white p-4 hover:border-slate-300 transition-colors"
      >
        <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
          <FileCheck2 class="h-4 w-4 text-brand-700" aria-hidden="true" />
          <span>Consent Records</span>
        </div>
        <p class="mt-1 text-xs text-slate-600">
          Configure synthetic consent rules, duration caps, and live withdrawals.
        </p>
      </RouterLink>

      <RouterLink
        to="/governance/audit"
        class="rounded-lg border border-slate-200 bg-white p-4 hover:border-slate-300 transition-colors"
      >
        <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
          <History class="h-4 w-4 text-brand-700" aria-hidden="true" />
          <span>Audit History</span>
        </div>
        <p class="mt-1 text-xs text-slate-600">
          Inspect immutable records of decisions, policy runs, and access attempts.
        </p>
      </RouterLink>
    </section>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import { filterAccessRequests, getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import { listAccessRequests } from '@/services/requests.service'
import { listDatasets, listResearchPurposes } from '@/services/datasets.service'
import { listLatestEvaluationsByRequest } from '@/services/governance.service'
import { listOrganisationMembers } from '@/services/users.service'
import type {
  AccessRequestRow,
  DatasetRow,
  PolicyEvaluationRow,
  ProfileRow,
  ResearchPurposeRow,
} from '@/types/database'
import type { PolicyDecision, RequestStatus, TableColumn } from '@/types/ui'

const requests = ref<AccessRequestRow[]>([])
const datasets = ref<DatasetRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const members = ref<ProfileRow[]>([])
const latestEvaluations = ref<Map<string, PolicyEvaluationRow>>(new Map())
const loading = ref(true)
const loadError = ref<string | null>(null)

// Filters
const search = ref('')
const statusFilter = ref<RequestStatus | ''>('')
const datasetFilter = ref('')
const policyFilter = ref<PolicyDecision | ''>('')

const datasetNamesById = computed(() => new Map(datasets.value.map((d) => [d.id, d.name])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))
const memberMap = computed(() => new Map(members.value.map((m) => [m.id, m])))

const filteredRequests = computed(() => {
  const base = filterAccessRequests(
    requests.value,
    {
      search: search.value,
      status: statusFilter.value,
      datasetId: datasetFilter.value,
    },
    datasetNamesById.value,
  )

  if (!policyFilter.value) return base
  return base.filter((req) => latestEvaluations.value.get(req.id)?.decision === policyFilter.value)
})

const hasActiveFilters = computed(() =>
  Boolean(search.value.trim() || statusFilter.value || datasetFilter.value || policyFilter.value),
)

function clearFilters() {
  search.value = ''
  statusFilter.value = ''
  datasetFilter.value = ''
  policyFilter.value = ''
}

const columns: TableColumn<AccessRequestRow>[] = [
  { key: 'project_title', label: 'Project & Dataset' },
  { key: 'requester_id', label: 'Requester' },
  { key: 'intended_purpose', label: 'Purpose & Duration' },
  { key: 'policy', label: 'Latest Policy' },
  { key: 'status', label: 'Status' },
  { key: 'created_at', label: 'Submitted' },
  { key: 'actions', label: 'Action', align: 'right' },
]

async function loadQueue() {
  loading.value = true
  loadError.value = null
  try {
    const [reqRows, dsRows, purposeRows, memberRows, evalMap] = await Promise.all([
      listAccessRequests(),
      listDatasets(),
      listResearchPurposes(),
      listOrganisationMembers(),
      listLatestEvaluationsByRequest(),
    ])
    requests.value = reqRows
    datasets.value = dsRows
    purposes.value = purposeRows
    members.value = memberRows
    latestEvaluations.value = evalMap
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load review queue.'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  void loadQueue()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Research Access Review Queue</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Inspect submitted requests, compare intended purposes against live consent records, and
          record governance recommendations or policy-gated final decisions.
        </p>
      </div>
      <AppButton variant="secondary" size="sm" :loading="loading" @click="loadQueue">
        <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
        Refresh
      </AppButton>
    </div>

    <!-- Filters -->
    <div class="rounded-lg border border-slate-200 bg-white p-4">
      <div class="grid gap-3 md:grid-cols-2 lg:grid-cols-5">
        <div class="relative lg:col-span-2">
          <label for="rq-search" class="sr-only">Search requests</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="rq-search"
            v-model="search"
            type="search"
            placeholder="Search project title, dataset, purpose, or IRB ref…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="rq-status" class="sr-only">Filter by status</label>
          <select
            id="rq-status"
            v-model="statusFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All statuses</option>
            <option value="pending">Pending</option>
            <option value="under_review">Under Review</option>
            <option value="approved">Approved</option>
            <option value="rejected">Rejected</option>
            <option value="revoked">Revoked</option>
            <option value="expired">Expired</option>
            <option value="withdrawn">Withdrawn</option>
          </select>
        </div>

        <div>
          <label for="rq-dataset" class="sr-only">Filter by dataset</label>
          <select
            id="rq-dataset"
            v-model="datasetFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All datasets</option>
            <option v-for="ds in datasets" :key="ds.id" :value="ds.id">{{ ds.name }}</option>
          </select>
        </div>

        <div>
          <label for="rq-policy" class="sr-only">Filter by latest policy decision</label>
          <select
            id="rq-policy"
            v-model="policyFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">Any policy result</option>
            <option value="ALLOW">Policy ALLOW</option>
            <option value="DENY">Policy DENY</option>
          </select>
        </div>
      </div>

      <div v-if="hasActiveFilters" class="mt-3 flex items-center justify-between text-xs text-slate-500">
        <span>Showing {{ filteredRequests.length }} of {{ requests.length }} requests</span>
        <button
          type="button"
          class="font-medium text-brand-700 hover:text-brand-800 underline cursor-pointer"
          @click="clearFilters"
        >
          Reset filters
        </button>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load review queue">
      {{ loadError }}
    </AlertBanner>

    <DataTable
      :columns="columns"
      :rows="filteredRequests"
      :loading="loading"
      empty-title="No access requests match your filters"
      empty-description="Submitted research access requests will appear here with live CPBAC policy eligibility status."
    >
      <template #cell-project_title="{ row }">
        <p class="font-medium text-slate-900">{{ row.project_title }}</p>
        <p class="mt-0.5 text-xs text-slate-500">
          {{ datasetNamesById.get(row.dataset_id) ?? 'Dataset' }}
        </p>
      </template>

      <template #cell-requester_id="{ row }">
        <p class="text-xs font-medium text-slate-900">
          {{ memberMap.get(row.requester_id)?.full_name ?? 'Researcher' }}
        </p>
        <p class="text-[11px] text-slate-500">
          {{ memberMap.get(row.requester_id)?.affiliation || memberMap.get(row.requester_id)?.email || '' }}
        </p>
      </template>

      <template #cell-intended_purpose="{ row }">
        <p class="text-xs font-medium text-slate-800">
          {{ purposeMap.get(row.intended_purpose)?.label ?? row.intended_purpose }}
        </p>
        <p class="text-[11px] text-slate-500">
          <span class="font-meta">{{ row.intended_purpose }}</span> ·
          {{ formatDurationDays(row.duration_days) }}
        </p>
      </template>

      <template #cell-policy="{ row }">
        <div v-if="latestEvaluations.get(row.id)" class="space-y-0.5">
          <StatusBadge :status="latestEvaluations.get(row.id)!.decision" mono />
          <p class="font-meta text-[10px] text-slate-400">
            {{ latestEvaluations.get(row.id)!.evaluation_context }}
          </p>
        </div>
        <span v-else class="text-xs text-slate-400">Not run</span>
      </template>

      <template #cell-status="{ row }">
        <StatusBadge :status="getEffectiveRequestStatus(row)" />
      </template>

      <template #cell-created_at="{ row }">
        <span class="text-xs text-slate-500 whitespace-nowrap">{{ formatDate(row.created_at) }}</span>
      </template>

      <template #cell-actions="{ row }">
        <RouterLink
          :to="`/governance/requests/${row.id}`"
          class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
        >
          Inspect &amp; Review
          <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
        </RouterLink>
      </template>
    </DataTable>
  </div>
</template>

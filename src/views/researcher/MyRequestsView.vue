<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, Database, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import { filterAccessRequests, getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import { listAccessRequests } from '@/services/requests.service'
import { listDatasets, listResearchPurposes } from '@/services/datasets.service'
import type { AccessRequestRow, DatasetRow, ResearchPurposeRow } from '@/types/database'
import type { RequestStatus, TableColumn } from '@/types/ui'

const requests = ref<AccessRequestRow[]>([])
const datasets = ref<DatasetRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

const search = ref('')
const statusFilter = ref<RequestStatus | ''>('')

const datasetNamesById = computed(() => new Map(datasets.value.map((d) => [d.id, d.name])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const filteredRequests = computed(() =>
  filterAccessRequests(
    requests.value,
    {
      search: search.value,
      status: statusFilter.value,
    },
    datasetNamesById.value,
  ),
)

const columns: TableColumn<AccessRequestRow>[] = [
  { key: 'project_title', label: 'Project & Dataset' },
  { key: 'intended_purpose', label: 'Intended Purpose' },
  { key: 'duration_days', label: 'Duration' },
  { key: 'status', label: 'Status' },
  { key: 'created_at', label: 'Submitted' },
  { key: 'actions', label: 'Action', align: 'right' },
]

async function loadMyRequests() {
  loading.value = true
  loadError.value = null
  try {
    const [requestRows, datasetRows, purposeRows] = await Promise.all([
      listAccessRequests(),
      listDatasets(),
      listResearchPurposes(),
    ])
    requests.value = requestRows
    datasets.value = datasetRows
    purposes.value = purposeRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load your access requests.'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  void loadMyRequests()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">My Access Requests</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Track the review status, governance feedback, and policy evaluation outcomes for all
          research access requests you have submitted.
        </p>
      </div>
      <div class="flex items-center gap-2">
        <AppButton variant="secondary" size="sm" :loading="loading" @click="loadMyRequests">
          <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
          Refresh
        </AppButton>
        <RouterLink to="/datasets">
          <AppButton variant="primary" size="sm">
            <Database class="h-3.5 w-3.5" aria-hidden="true" />
            Browse Datasets
          </AppButton>
        </RouterLink>
      </div>
    </div>

    <!-- Filters -->
    <div class="rounded-lg border border-slate-200 bg-white p-4">
      <div class="grid gap-3 sm:grid-cols-3">
        <div class="relative sm:col-span-2">
          <label for="myreq-search" class="sr-only">Search requests</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="myreq-search"
            v-model="search"
            type="search"
            placeholder="Search by project title, dataset, or purpose…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="myreq-status" class="sr-only">Filter by status</label>
          <select
            id="myreq-status"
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
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load access requests">
      {{ loadError }}
    </AlertBanner>

    <DataTable
      :columns="columns"
      :rows="filteredRequests"
      :loading="loading"
      empty-title="No access requests found"
      empty-description="Browse the Dataset Catalogue to submit your first purpose-bound research access request."
    >
      <template #cell-project_title="{ row }">
        <p class="font-medium text-slate-900">{{ row.project_title }}</p>
        <p class="mt-0.5 text-xs text-slate-500">
          {{ datasetNamesById.get(row.dataset_id) ?? 'Dataset' }}
        </p>
      </template>

      <template #cell-intended_purpose="{ row }">
        <p class="text-xs font-medium text-slate-800">
          {{ purposeMap.get(row.intended_purpose)?.label ?? row.intended_purpose }}
        </p>
        <p class="font-meta text-[11px] text-slate-500">{{ row.intended_purpose }}</p>
      </template>

      <template #cell-duration_days="{ row }">
        <span class="text-xs text-slate-700">{{ formatDurationDays(row.duration_days) }}</span>
      </template>

      <template #cell-status="{ row }">
        <div class="space-y-1">
          <StatusBadge :status="getEffectiveRequestStatus(row)" />
          <p
            v-if="row.status === 'approved' && row.approved_expires_at"
            class="text-[11px] text-slate-500"
          >
            Until {{ formatDate(row.approved_expires_at) }}
          </p>
        </div>
      </template>

      <template #cell-created_at="{ row }">
        <span class="text-xs text-slate-500 whitespace-nowrap">{{ formatDate(row.created_at) }}</span>
      </template>

      <template #cell-actions="{ row }">
        <RouterLink
          :to="`/requests/${row.id}`"
          class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
        >
          View
          <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
        </RouterLink>
      </template>
    </DataTable>
  </div>
</template>

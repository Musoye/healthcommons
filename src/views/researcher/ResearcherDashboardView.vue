<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, Database, FileText, RefreshCw } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import { useAuth } from '@/composables/useAuth'
import { computeRequestStats, getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate } from '@/lib/formatters'
import { listAccessRequests } from '@/services/requests.service'
import { listDatasets } from '@/services/datasets.service'
import type { AccessRequestRow, DatasetRow } from '@/types/database'
import type { TableColumn } from '@/types/ui'

const { profile } = useAuth()

const requests = ref<AccessRequestRow[]>([])
const datasets = ref<DatasetRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

const datasetNamesById = computed(() => new Map(datasets.value.map((d) => [d.id, d.name])))
const stats = computed(() => computeRequestStats(requests.value))
const recentRequests = computed(() => requests.value.slice(0, 5))

const columns: TableColumn<AccessRequestRow>[] = [
  { key: 'project_title', label: 'Project & Dataset' },
  { key: 'intended_purpose', label: 'Purpose' },
  { key: 'status', label: 'Status' },
  { key: 'created_at', label: 'Submitted' },
  { key: 'actions', label: '', align: 'right' },
]

async function loadDashboard() {
  loading.value = true
  loadError.value = null
  try {
    const [requestRows, datasetRows] = await Promise.all([
      listAccessRequests(),
      listDatasets(),
    ])
    requests.value = requestRows
    datasets.value = datasetRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load researcher dashboard.'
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
          Welcome, {{ profile?.full_name ?? 'Researcher' }}
        </h2>
        <p class="mt-1 text-sm text-slate-600">
          Discover approved dataset descriptions, submit purpose-bound requests, and monitor
          governance decisions.
        </p>
      </div>
      <div class="flex items-center gap-2">
        <AppButton variant="secondary" size="sm" :loading="loading" @click="loadDashboard">
          <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
          Refresh
        </AppButton>
        <RouterLink to="/datasets">
          <AppButton variant="primary" size="sm">
            <Database class="h-3.5 w-3.5" aria-hidden="true" />
            Explore Dataset Catalogue
          </AppButton>
        </RouterLink>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load dashboard summary">
      {{ loadError }}
    </AlertBanner>

    <!-- KPI Cards -->
    <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Active Datasets Available</p>
        <p class="mt-1 text-2xl font-semibold text-slate-900 font-meta">{{ datasets.length }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Pending / Under Review</p>
        <p class="mt-1 text-2xl font-semibold text-amber-700 font-meta">
          {{ stats.pending + stats.underReview }}
        </p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Approved Access Requests</p>
        <p class="mt-1 text-2xl font-semibold text-emerald-700 font-meta">{{ stats.approved }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-4">
        <p class="text-xs font-medium text-slate-500">Rejected / Revoked / Expired</p>
        <p class="mt-1 text-2xl font-semibold text-rose-700 font-meta">
          {{ stats.rejected + stats.revokedOrExpired }}
        </p>
      </div>
    </div>

    <!-- Recent Requests -->
    <section class="space-y-3">
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <FileText class="h-4 w-4 text-brand-700" aria-hidden="true" />
          <h3 class="text-sm font-semibold text-slate-900">Recent Access Requests</h3>
        </div>
        <RouterLink
          to="/requests"
          class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
        >
          View all requests
          <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
        </RouterLink>
      </div>

      <DataTable
        :columns="columns"
        :rows="recentRequests"
        :loading="loading"
        empty-title="You have not submitted any requests yet"
        empty-description="Inspect active datasets in the Dataset Catalogue to check permitted purposes and submit a research access request."
      >
        <template #cell-project_title="{ row }">
          <p class="font-medium text-slate-900">{{ row.project_title }}</p>
          <p class="mt-0.5 text-xs text-slate-500">
            {{ datasetNamesById.get(row.dataset_id) ?? 'Dataset' }}
          </p>
        </template>

        <template #cell-intended_purpose="{ row }">
          <span class="font-meta text-xs text-slate-700">{{ row.intended_purpose }}</span>
        </template>

        <template #cell-status="{ row }">
          <StatusBadge :status="getEffectiveRequestStatus(row)" />
        </template>

        <template #cell-created_at="{ row }">
          <span class="text-xs text-slate-500">{{ formatDate(row.created_at) }}</span>
        </template>

        <template #cell-actions="{ row }">
          <RouterLink
            :to="`/requests/${row.id}`"
            class="inline-flex items-center gap-1 text-xs font-medium text-brand-700 hover:text-brand-800"
          >
            Inspect
            <ArrowRight class="h-3.5 w-3.5" aria-hidden="true" />
          </RouterLink>
        </template>
      </DataTable>
    </section>
  </div>
</template>

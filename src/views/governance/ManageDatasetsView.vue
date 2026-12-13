<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { FolderPlus, Pencil, Plus, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import ConfirmModal from '@/components/ui/ConfirmModal.vue'
import DatasetFormModal from '@/components/domain/DatasetFormModal.vue'
import HealthDomainModal from '@/components/domain/HealthDomainModal.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { filterDatasets } from '@/lib/datasetFilters'
import { formatDate } from '@/lib/formatters'
import {
  createDataset,
  createHealthDomain,
  listDatasets,
  listHealthDomains,
  listResearchPurposes,
  updateDataset,
  updateDatasetStatus,
  type DatasetUpsertInput,
} from '@/services/datasets.service'
import type { DatasetRow, HealthDomainRow, ResearchPurposeRow } from '@/types/database'
import type { DatasetStatus, SensitivityLevel, TableColumn } from '@/types/ui'

const { profile, isOrgAdmin } = useAuth()
const toast = useToast()

const datasets = ref<DatasetRow[]>([])
const domains = ref<HealthDomainRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Filters
const search = ref('')
const domainFilter = ref('')
const sensitivityFilter = ref<SensitivityLevel | ''>('')
const statusFilter = ref<DatasetStatus | ''>('')
const purposeFilter = ref('')

// Dataset modal state
const datasetModalOpen = ref(false)
const editingDataset = ref<DatasetRow | null>(null)
const savingDataset = ref(false)
const datasetModalError = ref<string | null>(null)

// Domain modal state
const domainModalOpen = ref(false)
const savingDomain = ref(false)
const domainModalError = ref<string | null>(null)

// Status confirmation state
const statusTarget = ref<{ dataset: DatasetRow; nextStatus: DatasetStatus } | null>(null)
const updatingStatus = ref(false)

const domainMap = computed(() => new Map(domains.value.map((d) => [d.id, d])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const filteredDatasets = computed(() =>
  filterDatasets(datasets.value, {
    search: search.value,
    healthDomainId: domainFilter.value,
    sensitivityLevel: sensitivityFilter.value,
    status: statusFilter.value,
    purposeCode: purposeFilter.value,
  }),
)

const stats = computed(() => {
  const total = datasets.value.length
  const active = datasets.value.filter((d) => d.status === 'active').length
  const draft = datasets.value.filter((d) => d.status === 'draft').length
  const highOrRestricted = datasets.value.filter(
    (d) => d.sensitivity_level === 'high' || d.sensitivity_level === 'restricted',
  ).length
  return { total, active, draft, highOrRestricted }
})

const columns = computed<TableColumn<DatasetRow>[]>(() => {
  const base: TableColumn<DatasetRow>[] = [
    { key: 'name', label: 'Dataset & Owner' },
    { key: 'health_domain_id', label: 'Health Domain' },
    { key: 'sensitivity_level', label: 'Sensitivity' },
    { key: 'permitted_purposes', label: 'Permitted Purposes' },
    { key: 'status', label: 'Status' },
    { key: 'updated_at', label: 'Updated' },
  ]
  if (isOrgAdmin.value) {
    base.push({ key: 'actions', label: 'Actions', align: 'right' })
  }
  return base
})

const hasActiveFilters = computed(
  () =>
    Boolean(
      search.value.trim() ||
        domainFilter.value ||
        sensitivityFilter.value ||
        statusFilter.value ||
        purposeFilter.value,
    ),
)

function clearFilters() {
  search.value = ''
  domainFilter.value = ''
  sensitivityFilter.value = ''
  statusFilter.value = ''
  purposeFilter.value = ''
}

async function loadRegistry() {
  loading.value = true
  loadError.value = null
  try {
    const [datasetRows, domainRows, purposeRows] = await Promise.all([
      listDatasets(),
      listHealthDomains(),
      listResearchPurposes(),
    ])
    datasets.value = datasetRows
    domains.value = domainRows
    purposes.value = purposeRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load dataset registry.'
  } finally {
    loading.value = false
  }
}

function openCreateDataset() {
  editingDataset.value = null
  datasetModalError.value = null
  datasetModalOpen.value = true
}

function openEditDataset(row: DatasetRow) {
  editingDataset.value = row
  datasetModalError.value = null
  datasetModalOpen.value = true
}

async function handleSaveDataset(payload: DatasetUpsertInput) {
  if (!profile.value) return
  savingDataset.value = true
  datasetModalError.value = null

  try {
    if (editingDataset.value) {
      const updated = await updateDataset({
        datasetId: editingDataset.value.id,
        actorId: profile.value.id,
        input: payload,
      })
      datasets.value = datasets.value.map((d) => (d.id === updated.id ? updated : d))
      toast.success('Dataset updated', `${updated.name} metadata saved.`)
    } else {
      const created = await createDataset({
        organisationId: profile.value.organisation_id,
        actorId: profile.value.id,
        input: payload,
      })
      datasets.value = [created, ...datasets.value]
      toast.success('Dataset registered', `${created.name} added to the registry.`)
    }
    datasetModalOpen.value = false
  } catch (err) {
    datasetModalError.value = err instanceof Error ? err.message : 'Unable to save dataset.'
  } finally {
    savingDataset.value = false
  }
}

async function handleSaveDomain(payload: { name: string; code: string; description: string | null }) {
  if (!profile.value) return
  savingDomain.value = true
  domainModalError.value = null

  try {
    const created = await createHealthDomain({
      organisationId: profile.value.organisation_id,
      code: payload.code,
      name: payload.name,
      description: payload.description,
    })
    domains.value = [...domains.value, created].sort((a, b) => a.name.localeCompare(b.name))
    toast.success('Health domain added', `${created.name} is now available for datasets.`)
    domainModalOpen.value = false
  } catch (err) {
    domainModalError.value = err instanceof Error ? err.message : 'Unable to add health domain.'
  } finally {
    savingDomain.value = false
  }
}

function requestStatusChange(dataset: DatasetRow, nextStatus: DatasetStatus) {
  statusTarget.value = { dataset, nextStatus }
}

async function confirmStatusChange() {
  if (!statusTarget.value || !profile.value) return
  updatingStatus.value = true
  try {
    const { dataset, nextStatus } = statusTarget.value
    const updated = await updateDatasetStatus({
      datasetId: dataset.id,
      actorId: profile.value.id,
      status: nextStatus,
    })
    datasets.value = datasets.value.map((d) => (d.id === updated.id ? updated : d))
    toast.success('Dataset status updated', `${updated.name} is now ${nextStatus}.`)
    statusTarget.value = null
  } catch (err) {
    toast.error(
      'Status update failed',
      err instanceof Error ? err.message : 'Unable to update dataset status.',
    )
  } finally {
    updatingStatus.value = false
  }
}

onMounted(() => {
  void loadRegistry()
})
</script>

<template>
  <div class="space-y-6">
    <!-- Header -->
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Dataset Registry</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Steward metadata describing your organisation's multi-domain health datasets. Only
          <strong class="font-medium text-slate-800">Active</strong> datasets are visible to
          researchers.
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-2">
        <AppButton variant="secondary" size="sm" :loading="loading" @click="loadRegistry">
          <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
          Refresh
        </AppButton>
        <AppButton
          v-if="isOrgAdmin"
          variant="secondary"
          size="sm"
          @click="domainModalOpen = true"
        >
          <FolderPlus class="h-3.5 w-3.5" aria-hidden="true" />
          Add Health Domain
        </AppButton>
        <AppButton v-if="isOrgAdmin" variant="primary" size="sm" @click="openCreateDataset">
          <Plus class="h-4 w-4" aria-hidden="true" />
          Register Dataset
        </AppButton>
      </div>
    </div>

    <AlertBanner v-if="!isOrgAdmin" variant="info" title="Read-Only Governance View">
      As a Governance Reviewer, you can inspect all dataset metadata across lifecycle statuses. Only
      Organisation Administrators may register or edit datasets.
    </AlertBanner>

    <!-- KPI strip -->
    <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Total Registered</p>
        <p class="mt-1 text-2xl font-semibold text-slate-900 font-meta">{{ stats.total }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Active in Catalogue</p>
        <p class="mt-1 text-2xl font-semibold text-emerald-700 font-meta">{{ stats.active }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Draft (Hidden)</p>
        <p class="mt-1 text-2xl font-semibold text-slate-700 font-meta">{{ stats.draft }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">High / Restricted Sensitivity</p>
        <p class="mt-1 text-2xl font-semibold text-amber-700 font-meta">{{ stats.highOrRestricted }}</p>
      </div>
    </div>

    <!-- Filter bar -->
    <div class="rounded-lg border border-slate-200 bg-white p-4">
      <div class="grid gap-3 md:grid-cols-2 lg:grid-cols-5">
        <div class="relative lg:col-span-2">
          <label for="gov-ds-search" class="sr-only">Search datasets</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="gov-ds-search"
            v-model="search"
            type="search"
            placeholder="Search by dataset name, description, or owner…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="gov-ds-domain" class="sr-only">Filter by health domain</label>
          <select
            id="gov-ds-domain"
            v-model="domainFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All health domains</option>
            <option v-for="domain in domains" :key="domain.id" :value="domain.id">
              {{ domain.name }}
            </option>
          </select>
        </div>

        <div>
          <label for="gov-ds-sensitivity" class="sr-only">Filter by sensitivity</label>
          <select
            id="gov-ds-sensitivity"
            v-model="sensitivityFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All sensitivities</option>
            <option value="low">Low Sensitivity</option>
            <option value="moderate">Moderate Sensitivity</option>
            <option value="high">High Sensitivity</option>
            <option value="restricted">Restricted</option>
          </select>
        </div>

        <div>
          <label for="gov-ds-status" class="sr-only">Filter by status</label>
          <select
            id="gov-ds-status"
            v-model="statusFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All statuses</option>
            <option value="active">Active</option>
            <option value="draft">Draft</option>
            <option value="suspended">Suspended</option>
            <option value="archived">Archived</option>
          </select>
        </div>
      </div>

      <div class="mt-3 flex flex-wrap items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <label for="gov-ds-purpose" class="text-xs font-medium text-slate-500">Purpose:</label>
          <select
            id="gov-ds-purpose"
            v-model="purposeFilter"
            class="rounded-md border border-slate-300 bg-white px-2.5 py-1 text-xs text-slate-700 focus:border-brand-700"
          >
            <option value="">Any permitted purpose</option>
            <option v-for="purpose in purposes" :key="purpose.code" :value="purpose.code">
              {{ purpose.label }}
            </option>
          </select>
        </div>

        <button
          v-if="hasActiveFilters"
          type="button"
          class="text-xs font-medium text-brand-700 hover:text-brand-800 underline cursor-pointer"
          @click="clearFilters"
        >
          Reset filters
        </button>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load dataset registry">
      {{ loadError }}
    </AlertBanner>

    <!-- Table -->
    <DataTable
      :columns="columns"
      :rows="filteredDatasets"
      :loading="loading"
      empty-title="No datasets match your filters"
      empty-description="Adjust your search criteria or register a new synthetic dataset metadata entry."
    >
      <template #cell-name="{ row }">
        <p class="font-medium text-slate-900">{{ row.name }}</p>
        <p class="mt-0.5 text-xs text-slate-500">Owner: {{ row.data_owner }}</p>
      </template>

      <template #cell-health_domain_id="{ row }">
        <span class="text-xs font-medium text-slate-700">
          {{ domainMap.get(row.health_domain_id)?.name ?? 'Unknown Domain' }}
        </span>
      </template>

      <template #cell-sensitivity_level="{ row }">
        <StatusBadge :status="row.sensitivity_level" />
      </template>

      <template #cell-permitted_purposes="{ row }">
        <div class="flex flex-wrap gap-1 max-w-xs">
          <span
            v-for="code in row.permitted_purposes"
            :key="code"
            class="inline-flex rounded bg-slate-100 px-2 py-0.5 text-[11px] font-medium text-slate-700"
            :title="purposeMap.get(code)?.description"
          >
            {{ purposeMap.get(code)?.label ?? code }}
          </span>
        </div>
      </template>

      <template #cell-status="{ row }">
        <StatusBadge :status="row.status" />
      </template>

      <template #cell-updated_at="{ row }">
        <span class="text-xs text-slate-500 whitespace-nowrap">{{ formatDate(row.updated_at) }}</span>
      </template>

      <template #cell-actions="{ row }">
        <div class="flex items-center justify-end gap-1.5">
          <AppButton
            v-if="row.status === 'draft' || row.status === 'suspended'"
            variant="secondary"
            size="sm"
            @click="requestStatusChange(row, 'active')"
          >
            Activate
          </AppButton>
          <AppButton
            v-else-if="row.status === 'active'"
            variant="ghost"
            size="sm"
            @click="requestStatusChange(row, 'suspended')"
          >
            Suspend
          </AppButton>
          <AppButton variant="secondary" size="sm" @click="openEditDataset(row)">
            <Pencil class="h-3.5 w-3.5" aria-hidden="true" />
            Edit
          </AppButton>
        </div>
      </template>
    </DataTable>

    <DatasetFormModal
      :open="datasetModalOpen"
      :dataset="editingDataset"
      :domains="domains"
      :purposes="purposes"
      :saving="savingDataset"
      :server-error="datasetModalError"
      @close="datasetModalOpen = false"
      @save="handleSaveDataset"
    />

    <HealthDomainModal
      :open="domainModalOpen"
      :saving="savingDomain"
      :server-error="domainModalError"
      @close="domainModalOpen = false"
      @save="handleSaveDomain"
    />

    <ConfirmModal
      :open="Boolean(statusTarget)"
      :title="statusTarget?.nextStatus === 'active' ? 'Activate Dataset in Catalogue' : 'Suspend Dataset Access'"
      :description="
        statusTarget
          ? `Change status of '${statusTarget.dataset.name}' from ${statusTarget.dataset.status} to ${statusTarget.nextStatus}?`
          : undefined
      "
      :confirm-label="statusTarget?.nextStatus === 'active' ? 'Activate Dataset' : 'Suspend Dataset'"
      :confirm-variant="statusTarget?.nextStatus === 'active' ? 'primary' : 'danger'"
      :loading="updatingStatus"
      @close="statusTarget = null"
      @confirm="confirmStatusChange"
    >
      <p v-if="statusTarget?.nextStatus === 'active'">
        Activating this dataset makes its metadata discoverable to researchers in the Dataset
        Catalogue. Policy rules still require valid active consent before any access request can be
        approved.
      </p>
      <p v-else>
        Suspending this dataset hides it from the researcher catalogue and immediately causes live
        policy checks (<span class="font-meta">C3_DATASET_ACTIVE</span>) to return
        <span class="font-meta font-semibold">DENY</span>.
      </p>
    </ConfirmModal>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { Ban, Pencil, Plus, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import ConsentFormModal from '@/components/domain/ConsentFormModal.vue'
import WithdrawConsentModal from '@/components/domain/WithdrawConsentModal.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { filterConsentRecords, isConsentCurrentlyValid } from '@/lib/consentFilters'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import { listDatasets, listResearchPurposes } from '@/services/datasets.service'
import {
  createConsentRecord,
  listConsentRecords,
  recordConsentWithdrawal,
  updateConsentRecord,
  type ConsentUpsertInput,
} from '@/services/consents.service'
import type { ConsentRecordRow, DatasetRow, ResearchPurposeRow } from '@/types/database'
import type { ConsentStatus, TableColumn, WithdrawalStatus } from '@/types/ui'

const { profile, isOrgAdmin } = useAuth()
const toast = useToast()

const consents = ref<ConsentRecordRow[]>([])
const datasets = ref<DatasetRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Filters
const search = ref('')
const datasetFilter = ref('')
const statusFilter = ref<ConsentStatus | ''>('')
const withdrawalFilter = ref<WithdrawalStatus | ''>('')
const purposeFilter = ref('')

// Create/Edit modal state
const formModalOpen = ref(false)
const editingConsent = ref<ConsentRecordRow | null>(null)
const savingConsent = ref(false)
const formModalError = ref<string | null>(null)

// Withdrawal modal state
const withdrawingConsent = ref<ConsentRecordRow | null>(null)
const savingWithdrawal = ref(false)
const withdrawalModalError = ref<string | null>(null)

const datasetNamesById = computed(() => new Map(datasets.value.map((d) => [d.id, d.name])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const filteredConsents = computed(() =>
  filterConsentRecords(
    consents.value,
    {
      search: search.value,
      datasetId: datasetFilter.value,
      status: statusFilter.value,
      withdrawalStatus: withdrawalFilter.value,
      purposeCode: purposeFilter.value,
    },
    datasetNamesById.value,
  ),
)

const stats = computed(() => {
  const total = consents.value.length
  const effectiveNow = consents.value.filter((c) => isConsentCurrentlyValid(c)).length
  const withdrawn = consents.value.filter((c) => c.withdrawal_status !== 'not_withdrawn').length
  const inactiveOrExpired = consents.value.filter(
    (c) => c.status !== 'active' || !isConsentCurrentlyValid(c),
  ).length
  return { total, effectiveNow, withdrawn, inactiveOrExpired }
})

const columns = computed<TableColumn<ConsentRecordRow>[]>(() => {
  const base: TableColumn<ConsentRecordRow>[] = [
    { key: 'consent_reference', label: 'Consent & Dataset' },
    { key: 'permitted_purposes', label: 'Purposes & Restrictions' },
    { key: 'dates', label: 'Validity & Caps' },
    { key: 'status', label: 'Status' },
    { key: 'withdrawal_status', label: 'Withdrawal' },
  ]
  if (isOrgAdmin.value) {
    base.push({ key: 'actions', label: 'Actions', align: 'right' })
  }
  return base
})

const hasActiveFilters = computed(() =>
  Boolean(
    search.value.trim() ||
      datasetFilter.value ||
      statusFilter.value ||
      withdrawalFilter.value ||
      purposeFilter.value,
  ),
)

function clearFilters() {
  search.value = ''
  datasetFilter.value = ''
  statusFilter.value = ''
  withdrawalFilter.value = ''
  purposeFilter.value = ''
}

async function loadConsents() {
  loading.value = true
  loadError.value = null
  try {
    const [consentRows, datasetRows, purposeRows] = await Promise.all([
      listConsentRecords(),
      listDatasets(),
      listResearchPurposes(),
    ])
    consents.value = consentRows
    datasets.value = datasetRows
    purposes.value = purposeRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load consent records.'
  } finally {
    loading.value = false
  }
}

function openCreateConsent() {
  editingConsent.value = null
  formModalError.value = null
  formModalOpen.value = true
}

function openEditConsent(row: ConsentRecordRow) {
  editingConsent.value = row
  formModalError.value = null
  formModalOpen.value = true
}

function openWithdrawModal(row: ConsentRecordRow) {
  withdrawingConsent.value = row
  withdrawalModalError.value = null
}

async function handleSaveConsent(payload: ConsentUpsertInput) {
  if (!profile.value) return
  savingConsent.value = true
  formModalError.value = null

  try {
    if (editingConsent.value) {
      const updated = await updateConsentRecord({
        consentId: editingConsent.value.id,
        actorId: profile.value.id,
        input: payload,
      })
      consents.value = consents.value.map((c) => (c.id === updated.id ? updated : c))
      toast.success('Consent updated', `${updated.consent_reference} changes saved.`)
    } else {
      const created = await createConsentRecord({
        organisationId: profile.value.organisation_id,
        actorId: profile.value.id,
        input: payload,
      })
      consents.value = [created, ...consents.value]
      toast.success('Consent recorded', `${created.consent_reference} linked to dataset.`)
    }
    formModalOpen.value = false
  } catch (err) {
    formModalError.value = err instanceof Error ? err.message : 'Unable to save consent record.'
  } finally {
    savingConsent.value = false
  }
}

async function handleConfirmWithdrawal(payload: {
  withdrawalStatus: 'withdrawn' | 'partially_withdrawn'
  reason: string
}) {
  if (!withdrawingConsent.value || !profile.value) return
  savingWithdrawal.value = true
  withdrawalModalError.value = null

  try {
    const updated = await recordConsentWithdrawal({
      consentId: withdrawingConsent.value.id,
      actorId: profile.value.id,
      withdrawalStatus: payload.withdrawalStatus,
      withdrawalReason: payload.reason,
    })
    consents.value = consents.value.map((c) => (c.id === updated.id ? updated : c))
    toast.warning(
      'Consent withdrawal recorded',
      `${updated.consent_reference} is now marked ${payload.withdrawalStatus.replace('_', ' ')}.`,
    )
    withdrawingConsent.value = null
  } catch (err) {
    withdrawalModalError.value =
      err instanceof Error ? err.message : 'Unable to record consent withdrawal.'
  } finally {
    savingWithdrawal.value = false
  }
}

onMounted(() => {
  void loadConsents()
})
</script>

<template>
  <div class="space-y-6">
    <!-- Header -->
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Consent Management</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Maintain synthetic consent conditions governing each registered dataset. Policy checks
          evaluate these records live on every approval gate and simulated access verification.
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-2">
        <AppButton variant="secondary" size="sm" :loading="loading" @click="loadConsents">
          <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
          Refresh
        </AppButton>
        <AppButton
          v-if="isOrgAdmin"
          variant="primary"
          size="sm"
          :disabled="datasets.length === 0"
          @click="openCreateConsent"
        >
          <Plus class="h-4 w-4" aria-hidden="true" />
          Add Synthetic Consent
        </AppButton>
      </div>
    </div>

    <AlertBanner v-if="!isOrgAdmin" variant="info" title="Read-Only Reviewer Access">
      As a Governance Reviewer, you can inspect all synthetic consent records and restrictions when
      evaluating requests. Only Organisation Administrators can create, modify, or withdraw consents.
    </AlertBanner>

    <!-- KPI strip -->
    <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Total Consent Records</p>
        <p class="mt-1 text-2xl font-semibold text-slate-900 font-meta">{{ stats.total }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Effective Right Now</p>
        <p class="mt-1 text-2xl font-semibold text-emerald-700 font-meta">
          {{ stats.effectiveNow }}
        </p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Withdrawn / Partial</p>
        <p class="mt-1 text-2xl font-semibold text-rose-700 font-meta">{{ stats.withdrawn }}</p>
      </div>
      <div class="rounded-lg border border-slate-200 bg-white px-4 py-3.5">
        <p class="text-xs font-medium text-slate-500">Not Currently Effective</p>
        <p class="mt-1 text-2xl font-semibold text-slate-700 font-meta">
          {{ stats.inactiveOrExpired }}
        </p>
      </div>
    </div>

    <!-- Filters -->
    <div class="rounded-lg border border-slate-200 bg-white p-4">
      <div class="grid gap-3 md:grid-cols-2 lg:grid-cols-5">
        <div class="relative lg:col-span-2">
          <label for="cr-search" class="sr-only">Search consent records</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="cr-search"
            v-model="search"
            type="search"
            placeholder="Search reference, dataset, or restrictions…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="cr-filter-dataset" class="sr-only">Filter by dataset</label>
          <select
            id="cr-filter-dataset"
            v-model="datasetFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All datasets</option>
            <option v-for="ds in datasets" :key="ds.id" :value="ds.id">{{ ds.name }}</option>
          </select>
        </div>

        <div>
          <label for="cr-filter-status" class="sr-only">Filter by status</label>
          <select
            id="cr-filter-status"
            v-model="statusFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All statuses</option>
            <option value="active">Active</option>
            <option value="pending">Pending</option>
            <option value="suspended">Suspended</option>
            <option value="expired">Expired</option>
          </select>
        </div>

        <div>
          <label for="cr-filter-withdrawal" class="sr-only">Filter by withdrawal status</label>
          <select
            id="cr-filter-withdrawal"
            v-model="withdrawalFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All withdrawal states</option>
            <option value="not_withdrawn">Not Withdrawn</option>
            <option value="partially_withdrawn">Partially Withdrawn</option>
            <option value="withdrawn">Withdrawn</option>
          </select>
        </div>
      </div>

      <div class="mt-3 flex flex-wrap items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <label for="cr-filter-purpose" class="text-xs font-medium text-slate-500">
            Permitted purpose:
          </label>
          <select
            id="cr-filter-purpose"
            v-model="purposeFilter"
            class="rounded-md border border-slate-300 bg-white px-2.5 py-1 text-xs text-slate-700 focus:border-brand-700"
          >
            <option value="">Any purpose</option>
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

    <AlertBanner v-if="loadError" variant="error" title="Could not load consent records">
      {{ loadError }}
    </AlertBanner>

    <!-- Table -->
    <DataTable
      :columns="columns"
      :rows="filteredConsents"
      :loading="loading"
      empty-title="No consent records match your filters"
      empty-description="Add a synthetic consent record linked to a dataset so policy evaluations can verify consent conditions."
    >
      <template #cell-consent_reference="{ row }">
        <p class="font-meta text-xs font-semibold text-slate-900">{{ row.consent_reference }}</p>
        <p class="mt-0.5 text-xs text-slate-600">
          {{ datasetNamesById.get(row.dataset_id) ?? 'Unknown Dataset' }}
        </p>
      </template>

      <template #cell-permitted_purposes="{ row }">
        <div class="space-y-1.5 max-w-xs">
          <div class="flex flex-wrap gap-1">
            <span
              v-for="code in row.permitted_purposes"
              :key="`p-${code}`"
              class="inline-flex rounded bg-emerald-50 border border-emerald-200 px-1.5 py-0.5 text-[11px] font-medium text-emerald-800"
            >
              {{ purposeMap.get(code)?.label ?? code }}
            </span>
          </div>
          <div v-if="row.prohibited_purposes.length > 0" class="flex flex-wrap gap-1">
            <span
              v-for="code in row.prohibited_purposes"
              :key="`x-${code}`"
              class="inline-flex rounded bg-rose-50 border border-rose-200 px-1.5 py-0.5 text-[11px] font-medium text-rose-800"
            >
              No: {{ purposeMap.get(code)?.label ?? code }}
            </span>
          </div>
          <p v-if="row.restrictions_summary" class="text-xs text-slate-500 line-clamp-2">
            {{ row.restrictions_summary }}
          </p>
        </div>
      </template>

      <template #cell-dates="{ row }">
        <div class="text-xs text-slate-600 space-y-0.5 whitespace-nowrap">
          <p>Effective: <span class="font-medium text-slate-800">{{ formatDate(row.effective_date) }}</span></p>
          <p>
            Expiry:
            <span class="font-medium text-slate-800">
              {{ row.expiry_date ? formatDate(row.expiry_date) : 'No expiry' }}
            </span>
          </p>
          <p v-if="row.max_duration_days">
            Cap: <span class="font-medium text-slate-800">{{ formatDurationDays(row.max_duration_days) }}</span>
          </p>
          <p v-if="row.requires_ethics_approval" class="font-medium text-amber-800">
            Ethics ref required
          </p>
        </div>
      </template>

      <template #cell-status="{ row }">
        <div class="space-y-1">
          <StatusBadge :status="row.status" />
          <p
            v-if="isConsentCurrentlyValid(row)"
            class="text-[11px] font-medium text-emerald-700"
          >
            Effective now
          </p>
          <p v-else class="text-[11px] text-slate-400">Not effective</p>
        </div>
      </template>

      <template #cell-withdrawal_status="{ row }">
        <div class="space-y-1 max-w-[12rem]">
          <StatusBadge :status="row.withdrawal_status" />
          <p v-if="row.withdrawal_reason" class="text-[11px] text-rose-700 line-clamp-2">
            {{ row.withdrawal_reason }}
          </p>
        </div>
      </template>

      <template #cell-actions="{ row }">
        <div class="flex items-center justify-end gap-1.5">
          <AppButton
            v-if="row.withdrawal_status !== 'withdrawn'"
            variant="ghost"
            size="sm"
            class="text-rose-700 hover:bg-rose-50 hover:text-rose-800"
            @click="openWithdrawModal(row)"
          >
            <Ban class="h-3.5 w-3.5" aria-hidden="true" />
            Withdraw
          </AppButton>
          <AppButton variant="secondary" size="sm" @click="openEditConsent(row)">
            <Pencil class="h-3.5 w-3.5" aria-hidden="true" />
            Edit
          </AppButton>
        </div>
      </template>
    </DataTable>

    <ConsentFormModal
      :open="formModalOpen"
      :consent="editingConsent"
      :datasets="datasets"
      :purposes="purposes"
      :saving="savingConsent"
      :server-error="formModalError"
      @close="formModalOpen = false"
      @save="handleSaveConsent"
    />

    <WithdrawConsentModal
      :open="Boolean(withdrawingConsent)"
      :consent="withdrawingConsent"
      :dataset-name="withdrawingConsent ? datasetNamesById.get(withdrawingConsent.dataset_id) : ''"
      :saving="savingWithdrawal"
      :server-error="withdrawalModalError"
      @close="withdrawingConsent = null"
      @confirm="handleConfirmWithdrawal"
    />
  </div>
</template>

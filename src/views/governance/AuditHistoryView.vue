<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { ChevronLeft, ChevronRight, Eye, Lock, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import AuditDetailDrawer from '@/components/domain/AuditDetailDrawer.vue'
import { useAuth } from '@/composables/useAuth'
import {
  filterAuditRowsClient,
  formatAuditAction,
  formatEntityType,
  getAuditActionTone,
  type AuditActionCategory,
} from '@/lib/auditHelpers'
import { formatDateTime } from '@/lib/formatters'
import { listAuditLogs } from '@/services/audit.service'
import { listOrganisationMembers } from '@/services/users.service'
import type { AuditEntityType, AuditLogRow, ProfileRow } from '@/types/database'
import type { TableColumn } from '@/types/ui'

const { isOrgAdmin } = useAuth()

const rows = ref<AuditLogRow[]>([])
const totalCount = ref(0)
const members = ref<ProfileRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Server filters & pagination
const entityTypeFilter = ref<AuditEntityType | ''>('')
const dateFrom = ref('')
const dateTo = ref('')
const page = ref(1)
const pageSize = 25

// Client refinements
const search = ref('')
const categoryFilter = ref<AuditActionCategory>('')

// Drawer selection
const selectedEntry = ref<AuditLogRow | null>(null)

const memberMap = computed(() => new Map(members.value.map((m) => [m.id, m])))
const actorNamesById = computed(() => new Map(members.value.map((m) => [m.id, m.full_name])))

const visibleRows = computed(() =>
  filterAuditRowsClient(
    rows.value,
    {
      search: search.value,
      category: categoryFilter.value,
    },
    actorNamesById.value,
  ),
)

const totalPages = computed(() => Math.max(1, Math.ceil(totalCount.value / pageSize)))

const hasActiveFilters = computed(() =>
  Boolean(
    search.value.trim() ||
      categoryFilter.value ||
      entityTypeFilter.value ||
      dateFrom.value ||
      dateTo.value,
  ),
)

const columns: TableColumn<AuditLogRow>[] = [
  { key: 'created_at', label: 'Timestamp' },
  { key: 'actor_id', label: 'Actor & Role' },
  { key: 'action', label: 'Action' },
  { key: 'entity_type', label: 'Entity' },
  { key: 'summary', label: 'Summary' },
  { key: 'actions', label: 'Inspect', align: 'right' },
]

async function loadAuditPage() {
  loading.value = true
  loadError.value = null
  try {
    const [auditResult, memberRows] = await Promise.all([
      listAuditLogs({
        entityType: entityTypeFilter.value,
        dateFrom: dateFrom.value || undefined,
        dateTo: dateTo.value || undefined,
        page: page.value,
        pageSize,
      }),
      members.value.length > 0 ? Promise.resolve(members.value) : listOrganisationMembers(),
    ])
    rows.value = auditResult.rows
    totalCount.value = auditResult.totalCount
    members.value = memberRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load audit history.'
  } finally {
    loading.value = false
  }
}

function resetFilters() {
  search.value = ''
  categoryFilter.value = ''
  entityTypeFilter.value = ''
  dateFrom.value = ''
  dateTo.value = ''
  page.value = 1
}

watch([entityTypeFilter, dateFrom, dateTo], () => {
  page.value = 1
  void loadAuditPage()
})

watch(page, () => {
  void loadAuditPage()
})

onMounted(() => {
  void loadAuditPage()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <div class="flex items-center gap-2">
          <h2 class="text-xl font-semibold text-slate-900">Audit History</h2>
          <span
            class="inline-flex items-center gap-1 rounded-full border border-slate-200 bg-white px-2.5 py-0.5 text-[11px] font-medium text-slate-600"
          >
            <Lock class="h-3 w-3 text-brand-700" aria-hidden="true" />
            Append-Only Ledger
          </span>
        </div>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Tamper-resistant chronological log of dataset changes, consent updates and withdrawals,
          access requests, governance decisions, policy evaluations, and simulated access attempts.
        </p>
      </div>
      <AppButton variant="secondary" size="sm" :loading="loading" @click="loadAuditPage">
        <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
        Refresh
      </AppButton>
    </div>

    <AlertBanner v-if="!isOrgAdmin" variant="info" title="Reviewer Audit Scope">
      As a Governance Reviewer, you can inspect all governance-related audit records (datasets,
      consents, access requests, review decisions, and policy/access checks). Administrator role
      management events are scoped to Organisation Administrators via Row Level Security.
    </AlertBanner>

    <!-- Filter Bar -->
    <div class="rounded-lg border border-slate-200 bg-white p-4 space-y-3">
      <div class="grid gap-3 md:grid-cols-2 lg:grid-cols-5">
        <div class="relative lg:col-span-2">
          <label for="audit-search" class="sr-only">Search audit records</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="audit-search"
            v-model="search"
            type="search"
            placeholder="Filter current page by summary, actor, action, or ID…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="audit-category" class="sr-only">Filter by action category</label>
          <select
            id="audit-category"
            v-model="categoryFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All action categories</option>
            <option value="dataset">Dataset Events</option>
            <option value="consent">Consent Events</option>
            <option value="request_review">Requests &amp; Reviews</option>
            <option value="policy_access">Policy &amp; Access Checks</option>
            <option v-if="isOrgAdmin" value="permission">Permission Changes</option>
          </select>
        </div>

        <div>
          <label for="audit-entity" class="sr-only">Filter by entity type</label>
          <select
            id="audit-entity"
            v-model="entityTypeFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">All entity types</option>
            <option value="dataset">Dataset</option>
            <option value="consent_record">Consent Record</option>
            <option value="access_request">Access Request</option>
            <option value="review_decision">Review Decision</option>
            <option value="policy_evaluation">Policy Evaluation</option>
            <option v-if="isOrgAdmin" value="profile">User Profile</option>
          </select>
        </div>

        <div class="flex items-center gap-2">
          <div class="flex-1">
            <label for="audit-from" class="sr-only">From date</label>
            <input
              id="audit-from"
              v-model="dateFrom"
              type="date"
              title="From date"
              class="block w-full rounded-md border border-slate-300 bg-white px-2.5 py-2 text-xs text-slate-700 focus:border-brand-700"
            />
          </div>
          <div class="flex-1">
            <label for="audit-to" class="sr-only">To date</label>
            <input
              id="audit-to"
              v-model="dateTo"
              type="date"
              title="To date"
              class="block w-full rounded-md border border-slate-300 bg-white px-2.5 py-2 text-xs text-slate-700 focus:border-brand-700"
            />
          </div>
        </div>
      </div>

      <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500">
        <span>
          Total matching records: <strong class="font-meta text-slate-800">{{ totalCount }}</strong>
        </span>
        <button
          v-if="hasActiveFilters"
          type="button"
          class="font-medium text-brand-700 hover:text-brand-800 underline cursor-pointer"
          @click="resetFilters"
        >
          Reset filters
        </button>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load audit history">
      {{ loadError }}
    </AlertBanner>

    <DataTable
      :columns="columns"
      :rows="visibleRows"
      :loading="loading"
      empty-title="No audit events match your filters"
      empty-description="Governance actions, consent changes, and simulated access attempts are automatically logged here."
    >
      <template #cell-created_at="{ row }">
        <span class="font-meta text-xs text-slate-600 whitespace-nowrap">
          {{ formatDateTime(row.created_at) }}
        </span>
      </template>

      <template #cell-actor_id="{ row }">
        <p class="text-xs font-medium text-slate-900">
          {{
            row.actor_id
              ? (memberMap.get(row.actor_id)?.full_name ?? 'Organisation User')
              : 'System Seed'
          }}
        </p>
        <p class="font-meta text-[11px] text-slate-500">{{ row.actor_role }}</p>
      </template>

      <template #cell-action="{ row }">
        <div class="space-y-0.5">
          <StatusBadge
            :status="row.action"
            :label="formatAuditAction(row.action)"
            :tone="getAuditActionTone(row.action)"
          />
          <p class="font-meta text-[10px] text-slate-400">{{ row.action }}</p>
        </div>
      </template>

      <template #cell-entity_type="{ row }">
        <span class="text-xs font-medium text-slate-700 whitespace-nowrap">
          {{ formatEntityType(row.entity_type) }}
        </span>
      </template>

      <template #cell-summary="{ row }">
        <p class="text-xs text-slate-700 max-w-md line-clamp-2">{{ row.summary }}</p>
      </template>

      <template #cell-actions="{ row }">
        <AppButton variant="ghost" size="sm" @click="selectedEntry = row">
          <Eye class="h-3.5 w-3.5" aria-hidden="true" />
          Details
        </AppButton>
      </template>
    </DataTable>

    <!-- Pagination -->
    <div
      v-if="totalCount > pageSize"
      class="flex items-center justify-between rounded-lg border border-slate-200 bg-white px-4 py-3 text-xs text-slate-600"
    >
      <span>
        Page <strong class="font-meta text-slate-900">{{ page }}</strong> of
        <strong class="font-meta text-slate-900">{{ totalPages }}</strong>
      </span>
      <div class="flex items-center gap-2">
        <AppButton
          variant="secondary"
          size="sm"
          :disabled="page <= 1 || loading"
          @click="page--"
        >
          <ChevronLeft class="h-3.5 w-3.5" aria-hidden="true" />
          Previous
        </AppButton>
        <AppButton
          variant="secondary"
          size="sm"
          :disabled="page >= totalPages || loading"
          @click="page++"
        >
          Next
          <ChevronRight class="h-3.5 w-3.5" aria-hidden="true" />
        </AppButton>
      </div>
    </div>

    <AuditDetailDrawer
      :entry="selectedEntry"
      :actor="selectedEntry?.actor_id ? (memberMap.get(selectedEntry.actor_id) ?? null) : null"
      @close="selectedEntry = null"
    />
  </div>
</template>

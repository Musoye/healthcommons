<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ArrowRight, Database, RefreshCw, Search } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import { filterDatasets } from '@/lib/datasetFilters'
import {
  listDatasets,
  listHealthDomains,
  listResearchPurposes,
} from '@/services/datasets.service'
import type { DatasetRow, HealthDomainRow, ResearchPurposeRow } from '@/types/database'
import type { SensitivityLevel } from '@/types/ui'

const datasets = ref<DatasetRow[]>([])
const domains = ref<HealthDomainRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

const search = ref('')
const domainFilter = ref('')
const sensitivityFilter = ref<SensitivityLevel | ''>('')
const purposeFilter = ref('')

const domainMap = computed(() => new Map(domains.value.map((d) => [d.id, d])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const filteredDatasets = computed(() =>
  filterDatasets(datasets.value, {
    search: search.value,
    healthDomainId: domainFilter.value,
    sensitivityLevel: sensitivityFilter.value,
    purposeCode: purposeFilter.value,
  }),
)

const hasActiveFilters = computed(() =>
  Boolean(search.value.trim() || domainFilter.value || sensitivityFilter.value || purposeFilter.value),
)

function clearFilters() {
  search.value = ''
  domainFilter.value = ''
  sensitivityFilter.value = ''
  purposeFilter.value = ''
}

async function loadCatalogue() {
  loading.value = true
  loadError.value = null
  try {
    const [datasetRows, domainRows, purposeRows] = await Promise.all([
      listDatasets(),
      listHealthDomains(),
      listResearchPurposes(),
    ])
    // RLS already guarantees researchers receive only status = 'active' rows
    datasets.value = datasetRows
    domains.value = domainRows
    purposes.value = purposeRows
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load dataset catalogue.'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  void loadCatalogue()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Dataset Catalogue</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Browse active dataset metadata stewarded by your organisation. Review permitted research
          purposes and sensitivity requirements before submitting an access request.
        </p>
      </div>
      <AppButton variant="secondary" size="sm" :loading="loading" @click="loadCatalogue">
        <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
        Refresh
      </AppButton>
    </div>

    <!-- Filters -->
    <div class="rounded-lg border border-slate-200 bg-white p-4">
      <div class="grid gap-3 md:grid-cols-2 lg:grid-cols-4">
        <div class="relative">
          <label for="cat-search" class="sr-only">Search active datasets</label>
          <Search
            class="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400"
            aria-hidden="true"
          />
          <input
            id="cat-search"
            v-model="search"
            type="search"
            placeholder="Search datasets…"
            class="block w-full rounded-md border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 placeholder:text-slate-400 focus:border-brand-700"
          />
        </div>

        <div>
          <label for="cat-domain" class="sr-only">Health domain</label>
          <select
            id="cat-domain"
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
          <label for="cat-sensitivity" class="sr-only">Sensitivity</label>
          <select
            id="cat-sensitivity"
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
          <label for="cat-purpose" class="sr-only">Permitted purpose</label>
          <select
            id="cat-purpose"
            v-model="purposeFilter"
            class="block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-700 focus:border-brand-700"
          >
            <option value="">Any permitted purpose</option>
            <option v-for="purpose in purposes" :key="purpose.code" :value="purpose.code">
              {{ purpose.label }}
            </option>
          </select>
        </div>
      </div>

      <div v-if="hasActiveFilters" class="mt-3 flex items-center justify-between text-xs text-slate-500">
        <span>Showing {{ filteredDatasets.length }} of {{ datasets.length }} active datasets</span>
        <button
          type="button"
          class="font-medium text-brand-700 hover:text-brand-800 underline cursor-pointer"
          @click="clearFilters"
        >
          Reset filters
        </button>
      </div>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Could not load dataset catalogue">
      {{ loadError }}
    </AlertBanner>

    <!-- Loading skeleton -->
    <div v-if="loading" class="grid gap-4 md:grid-cols-2">
      <div
        v-for="n in 4"
        :key="n"
        class="rounded-lg border border-slate-200 bg-white p-5 space-y-3"
      >
        <div class="h-5 w-2/3 animate-pulse rounded bg-slate-200" />
        <div class="h-4 w-full animate-pulse rounded bg-slate-100" />
        <div class="h-4 w-5/6 animate-pulse rounded bg-slate-100" />
      </div>
    </div>

    <!-- Empty state -->
    <EmptyState
      v-else-if="filteredDatasets.length === 0"
      :icon="Database"
      :title="hasActiveFilters ? 'No matching datasets found' : 'No active datasets published yet'"
      :description="
        hasActiveFilters
          ? 'Try broadening your search or clearing one of the domain/purpose filters.'
          : 'When an Organisation Administrator activates datasets, their governance metadata will appear here.'
      "
    >
      <template v-if="hasActiveFilters" #action>
        <AppButton variant="secondary" size="sm" @click="clearFilters">Clear Filters</AppButton>
      </template>
    </EmptyState>

    <!-- Dataset cards -->
    <div v-else class="grid gap-4 md:grid-cols-2">
      <article
        v-for="dataset in filteredDatasets"
        :key="dataset.id"
        class="flex flex-col justify-between rounded-lg border border-slate-200 bg-white p-5 transition-colors hover:border-slate-300"
      >
        <div class="space-y-3">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <span class="text-xs font-medium text-brand-700">
              {{ domainMap.get(dataset.health_domain_id)?.name ?? 'Health Domain' }}
            </span>
            <StatusBadge :status="dataset.sensitivity_level" />
          </div>

          <div>
            <h3 class="text-base font-semibold text-slate-900">{{ dataset.name }}</h3>
            <p class="mt-1 text-xs text-slate-500">Data Owner: {{ dataset.data_owner }}</p>
          </div>

          <p class="text-sm text-slate-600 line-clamp-3">{{ dataset.description }}</p>

          <div>
            <p class="text-[11px] font-semibold uppercase tracking-wide text-slate-500">
              Permitted Purposes
            </p>
            <div class="mt-1.5 flex flex-wrap gap-1.5">
              <span
                v-for="code in dataset.permitted_purposes"
                :key="code"
                class="rounded bg-slate-100 px-2 py-0.5 text-xs font-medium text-slate-700"
              >
                {{ purposeMap.get(code)?.label ?? code }}
              </span>
            </div>
          </div>
        </div>

        <div class="mt-5 flex items-center justify-between border-t border-slate-100 pt-4">
          <RouterLink
            :to="`/datasets/${dataset.id}`"
            class="inline-flex items-center gap-1.5 text-sm font-medium text-brand-700 hover:text-brand-800"
          >
            Inspect Metadata &amp; Governance
            <ArrowRight class="h-4 w-4" aria-hidden="true" />
          </RouterLink>
        </div>
      </article>
    </div>
  </div>
</template>

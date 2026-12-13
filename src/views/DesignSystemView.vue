<script setup lang="ts">
import { ref } from 'vue'
import { Database, ShieldCheck } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import ConfirmModal from '@/components/ui/ConfirmModal.vue'
import DataTable from '@/components/ui/DataTable.vue'
import { formatDate, formatDurationDays } from '@/lib/formatters'
import type { TableColumn } from '@/types/ui'

interface SampleRequestRow {
  id: string
  reference: string
  dataset: string
  purpose: string
  sensitivity: string
  durationDays: number
  status: string
  policyDecision: string
  submittedAt: string
}

const sampleColumns: TableColumn<SampleRequestRow>[] = [
  { key: 'reference', label: 'Reference', cellClass: 'font-meta text-xs text-slate-600' },
  { key: 'dataset', label: 'Dataset' },
  { key: 'purpose', label: 'Intended Purpose' },
  { key: 'sensitivity', label: 'Sensitivity' },
  { key: 'durationDays', label: 'Duration' },
  { key: 'policyDecision', label: 'Policy Check' },
  { key: 'status', label: 'Status' },
]

const sampleRows: SampleRequestRow[] = [
  {
    id: '1',
    reference: 'REQ-2026-001',
    dataset: 'Synthetic Maternal Care Outcomes 2025',
    purpose: 'maternal_health',
    sensitivity: 'high',
    durationDays: 90,
    status: 'approved',
    policyDecision: 'ALLOW',
    submittedAt: '2026-12-01T09:15:00Z',
  },
  {
    id: '2',
    reference: 'REQ-2026-002',
    dataset: 'Community Mental Health Utilisation (Synthetic)',
    purpose: 'commercial_product_dev',
    sensitivity: 'restricted',
    durationDays: 180,
    status: 'rejected',
    policyDecision: 'DENY',
    submittedAt: '2026-12-05T14:40:00Z',
  },
  {
    id: '3',
    reference: 'REQ-2026-003',
    dataset: 'General Primary Care Preventive Screening',
    purpose: 'community_epidemiology',
    sensitivity: 'moderate',
    durationDays: 120,
    status: 'under_review',
    policyDecision: 'ALLOW',
    submittedAt: '2026-12-10T11:05:00Z',
  },
]

const tableLoading = ref(false)
const showEmptyTable = ref(false)
const modalOpen = ref(false)
const bannerVisible = ref(true)
</script>

<template>
  <div class="space-y-8">
    <div class="flex flex-col gap-1">
      <p class="font-meta text-xs font-medium uppercase tracking-wider text-brand-700">
        HealthCommons · Design System Reference
      </p>
      <h2 class="text-xl font-semibold text-slate-900">Clinical Governance UI Primitives</h2>
      <p class="max-w-3xl text-sm text-slate-600">
        Accessible, calm, high-legibility components designed for health data governance workflows.
        Sample values below are static placeholders to verify layout, contrast, and interaction states.
      </p>
    </div>

    <!-- Alerts -->
    <section class="space-y-3">
      <h3 class="text-sm font-semibold text-slate-900">Status &amp; Policy Alerts</h3>
      <div class="grid gap-3">
        <AlertBanner
          v-if="bannerVisible"
          variant="info"
          title="Policy Version cpbac-v1.0.0 Active"
          dismissible
          @dismiss="bannerVisible = false"
        >
          Server-side policy evaluations enforce role, organisation boundary, dataset purpose, live consent status, and ethics safeguards before granting access.
        </AlertBanner>
        <AlertBanner variant="success" title="Policy Check Passed (ALLOW)">
          All 8 pre-approval conditions satisfied against synthetic consent record
          <span class="font-meta">CONSENT-MCH-2026-001</span>.
        </AlertBanner>
        <AlertBanner variant="warning" title="Consent Expiring Soon">
          Consent <span class="font-meta">CONSENT-GCH-2026-003</span> expires on {{ formatDate('2026-12-31') }}.
        </AlertBanner>
        <AlertBanner variant="error" title="Access Denied (DENY — C5_CONSENT_ACTIVE)">
          Linked consent record was marked withdrawn. Live access verification blocked automatically.
        </AlertBanner>
      </div>
    </section>

    <!-- Buttons & Modal -->
    <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
      <h3 class="text-sm font-semibold text-slate-900">Actions &amp; Confirmation Modal</h3>
      <div class="flex flex-wrap items-center gap-3">
        <AppButton variant="primary">Approve Request</AppButton>
        <AppButton variant="secondary">Record Recommendation</AppButton>
        <AppButton variant="danger" @click="modalOpen = true">Withdraw Consent</AppButton>
        <AppButton variant="ghost">Cancel</AppButton>
        <AppButton variant="primary" loading>Evaluating Policy</AppButton>
        <AppButton variant="secondary" disabled>Disabled Action</AppButton>
      </div>
    </section>

    <!-- Status Badges -->
    <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
      <h3 class="text-sm font-semibold text-slate-900">Semantic Status &amp; Policy Badges</h3>
      <div class="space-y-3">
        <div class="flex flex-wrap items-center gap-2">
          <span class="w-28 text-xs font-medium text-slate-500">Requests</span>
          <StatusBadge status="pending" />
          <StatusBadge status="under_review" />
          <StatusBadge status="approved" />
          <StatusBadge status="rejected" />
          <StatusBadge status="revoked" />
          <StatusBadge status="expired" />
          <StatusBadge status="withdrawn" />
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <span class="w-28 text-xs font-medium text-slate-500">Sensitivity</span>
          <StatusBadge status="low" />
          <StatusBadge status="moderate" />
          <StatusBadge status="high" />
          <StatusBadge status="restricted" />
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <span class="w-28 text-xs font-medium text-slate-500">Policy / Consent</span>
          <StatusBadge status="ALLOW" mono />
          <StatusBadge status="DENY" mono />
          <StatusBadge status="not_withdrawn" />
          <StatusBadge status="partially_withdrawn" />
          <StatusBadge status="draft" />
          <StatusBadge status="archived" />
        </div>
      </div>
    </section>

    <!-- Data Table States -->
    <section class="space-y-3">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 class="text-sm font-semibold text-slate-900">Governance Data Table</h3>
          <p class="text-xs text-slate-500">Toggle loading skeleton and empty state views below.</p>
        </div>
        <div class="flex items-center gap-2">
          <AppButton variant="secondary" size="sm" @click="tableLoading = !tableLoading">
            {{ tableLoading ? 'Hide Loading State' : 'Simulate Loading' }}
          </AppButton>
          <AppButton variant="secondary" size="sm" @click="showEmptyTable = !showEmptyTable">
            {{ showEmptyTable ? 'Show Sample Rows' : 'Simulate Empty State' }}
          </AppButton>
        </div>
      </div>

      <DataTable
        :columns="sampleColumns"
        :rows="showEmptyTable ? [] : sampleRows"
        :loading="tableLoading"
        empty-title="No research access requests yet"
        empty-description="Submitted requests will appear here along with their consent-aware policy evaluation status."
      >
        <template #cell-dataset="{ row }">
          <p class="font-medium text-slate-900">{{ row.dataset }}</p>
          <p class="mt-0.5 text-xs text-slate-500">Submitted {{ formatDate(row.submittedAt) }}</p>
        </template>
        <template #cell-purpose="{ row }">
          <span class="font-meta text-xs text-slate-700">{{ row.purpose }}</span>
        </template>
        <template #cell-sensitivity="{ row }">
          <StatusBadge :status="row.sensitivity" />
        </template>
        <template #cell-durationDays="{ row }">
          {{ formatDurationDays(row.durationDays) }}
        </template>
        <template #cell-policyDecision="{ row }">
          <StatusBadge :status="row.policyDecision" mono />
        </template>
        <template #cell-status="{ row }">
          <StatusBadge :status="row.status" />
        </template>
      </DataTable>
    </section>

    <!-- Standalone Empty State Example -->
    <section class="space-y-3">
      <h3 class="text-sm font-semibold text-slate-900">Empty State Pattern</h3>
      <EmptyState
        :icon="Database"
        title="No datasets registered in this domain"
        description="Register synthetic dataset metadata to begin configuring consent conditions and receiving research access requests."
      >
        <template #action>
          <AppButton variant="primary" size="sm">
            <ShieldCheck class="h-4 w-4" aria-hidden="true" />
            Register Dataset
          </AppButton>
        </template>
      </EmptyState>
    </section>

    <ConfirmModal
      :open="modalOpen"
      title="Confirm Synthetic Consent Withdrawal"
      description="Withdrawing a consent record immediately blocks subsequent policy evaluations for dependent datasets."
      confirm-label="Withdraw Consent"
      confirm-variant="danger"
      @close="modalOpen = false"
      @confirm="modalOpen = false"
    >
      <p>
        This is a static UI modal preview. In Consent Management, confirming withdrawal records a
        mandatory reason and writes an immutable entry to the audit ledger.
      </p>
    </ConfirmModal>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { ArrowLeft, Ban, Clock, FileText, PlayCircle } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import ConfirmModal from '@/components/ui/ConfirmModal.vue'
import PolicyEvaluationCard from '@/components/domain/PolicyEvaluationCard.vue'
import { useToast } from '@/composables/useToast'
import { getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate, formatDateTime, formatDurationDays } from '@/lib/formatters'
import {
  getAccessRequestById,
  listRequestDecisions,
  listRequestPolicyEvaluations,
  withdrawAccessRequest,
} from '@/services/requests.service'
import { evaluateAccessPolicy, toPolicyEvaluationResult } from '@/services/policy.service'
import { getDatasetById, listResearchPurposes } from '@/services/datasets.service'
import type {
  AccessRequestRow,
  DatasetRow,
  PolicyEvaluationRow,
  ResearchPurposeRow,
  ReviewDecisionRow,
} from '@/types/database'
import type { PolicyEvaluationResult } from '@/types/policy'

const route = useRoute()
const toast = useToast()

const request = ref<AccessRequestRow | null>(null)
const dataset = ref<DatasetRow | null>(null)
const purposes = ref<ResearchPurposeRow[]>([])
const decisions = ref<ReviewDecisionRow[]>([])
const evaluations = ref<PolicyEvaluationResult[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Live simulated access check state
const runningAccessCheck = ref(false)
const accessCheckError = ref<string | null>(null)

// Withdraw modal
const withdrawModalOpen = ref(false)
const withdrawReason = ref('')
const withdrawing = ref(false)
const withdrawError = ref<string | null>(null)

const effectiveStatus = computed(() =>
  request.value ? getEffectiveRequestStatus(request.value) : 'pending',
)

const purposeDetail = computed(() => {
  if (!request.value) return null
  return purposes.value.find((p) => p.code === request.value?.intended_purpose) ?? null
})

const latestEvaluation = computed<PolicyEvaluationResult | null>(
  () => evaluations.value[0] ?? null,
)

async function loadRequest() {
  const id = String(route.params.id ?? '')
  if (!id) {
    loading.value = false
    return
  }

  loading.value = true
  loadError.value = null
  try {
    const [reqRow, purposeRows] = await Promise.all([
      getAccessRequestById(id),
      listResearchPurposes(),
    ])
    request.value = reqRow
    purposes.value = purposeRows

    if (reqRow) {
      const [ds, decisionRows, evalRows] = await Promise.all([
        getDatasetById(reqRow.dataset_id),
        listRequestDecisions(reqRow.id),
        listRequestPolicyEvaluations(reqRow.id),
      ])
      dataset.value = ds
      decisions.value = decisionRows
      evaluations.value = (evalRows as PolicyEvaluationRow[]).map(toPolicyEvaluationResult)
    }
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load access request.'
  } finally {
    loading.value = false
  }
}

async function handleRunAccessCheck() {
  if (!request.value) return
  runningAccessCheck.value = true
  accessCheckError.value = null

  try {
    const result = await evaluateAccessPolicy(request.value.id, 'access_check')
    evaluations.value = [result, ...evaluations.value]
    if (result.decision === 'ALLOW') {
      toast.success('Simulated Access Check: ALLOW', result.reason)
    } else {
      toast.warning('Simulated Access Check: DENY', result.reason)
    }
  } catch (err) {
    accessCheckError.value =
      err instanceof Error ? err.message : 'Unable to run simulated access check.'
  } finally {
    runningAccessCheck.value = false
  }
}

async function handleConfirmWithdraw() {
  if (!request.value) return
  withdrawing.value = true
  withdrawError.value = null

  try {
    const updated = await withdrawAccessRequest(request.value.id, withdrawReason.value)
    request.value = updated
    withdrawModalOpen.value = false
    withdrawReason.value = ''
    toast.info('Request withdrawn', 'Your pending access request has been withdrawn.')
  } catch (err) {
    withdrawError.value = err instanceof Error ? err.message : 'Unable to withdraw request.'
  } finally {
    withdrawing.value = false
  }
}

onMounted(() => {
  void loadRequest()
})
</script>

<template>
  <div class="space-y-6">
    <div>
      <RouterLink
        to="/requests"
        class="inline-flex items-center gap-1.5 text-sm font-medium text-slate-600 hover:text-slate-900"
      >
        <ArrowLeft class="h-4 w-4" aria-hidden="true" />
        Back to My Access Requests
      </RouterLink>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Error loading access request">
      {{ loadError }}
    </AlertBanner>

    <div v-if="loading" class="rounded-lg border border-slate-200 bg-white p-6 space-y-4">
      <div class="h-6 w-1/2 animate-pulse rounded bg-slate-200" />
      <div class="h-4 w-full animate-pulse rounded bg-slate-100" />
      <div class="h-4 w-3/4 animate-pulse rounded bg-slate-100" />
    </div>

    <EmptyState
      v-else-if="!request"
      :icon="FileText"
      title="Access request not found"
      description="This request does not exist or belongs to another account."
    >
      <template #action>
        <RouterLink to="/requests">
          <AppButton variant="secondary" size="sm">Return to My Requests</AppButton>
        </RouterLink>
      </template>
    </EmptyState>

    <template v-else>
      <!-- Header Summary -->
      <section class="rounded-lg border border-slate-200 bg-white p-6">
        <div class="flex flex-wrap items-start justify-between gap-4">
          <div class="space-y-2">
            <div class="flex flex-wrap items-center gap-2">
              <StatusBadge :status="effectiveStatus" />
              <span class="font-meta text-xs text-slate-500">
                ID: {{ request.id.slice(0, 8) }}
              </span>
            </div>
            <h2 class="text-xl font-semibold text-slate-900">{{ request.project_title }}</h2>
            <p class="text-sm text-slate-600">
              Dataset:
              <RouterLink
                v-if="dataset"
                :to="`/datasets/${dataset.id}`"
                class="font-medium text-brand-700 hover:underline"
              >
                {{ dataset.name }}
              </RouterLink>
              <span v-else class="font-medium text-slate-800">Dataset unavailable</span>
              · Submitted {{ formatDateTime(request.created_at) }}
            </p>
          </div>

          <div class="flex flex-wrap items-center gap-2">
            <AppButton
              variant="primary"
              size="sm"
              :loading="runningAccessCheck"
              @click="handleRunAccessCheck"
            >
              <PlayCircle class="h-4 w-4" aria-hidden="true" />
              Run Simulated Access Check
            </AppButton>
            <AppButton
              v-if="request.status === 'pending'"
              variant="secondary"
              size="sm"
              class="text-rose-700 border-rose-200 hover:bg-rose-50"
              @click="withdrawModalOpen = true"
            >
              <Ban class="h-3.5 w-3.5" aria-hidden="true" />
              Withdraw Request
            </AppButton>
          </div>
        </div>

        <AlertBanner
          v-if="accessCheckError"
          variant="error"
          title="Simulated access check failed"
          class="mt-4"
        >
          {{ accessCheckError }}
        </AlertBanner>

        <AlertBanner
          v-if="request.decision_summary"
          :variant="
            effectiveStatus === 'approved'
              ? 'success'
              : effectiveStatus === 'rejected' || effectiveStatus === 'revoked'
                ? 'error'
                : 'info'
          "
          title="Governance Decision Summary"
          class="mt-5"
        >
          {{ request.decision_summary }}
          <span v-if="request.approved_expires_at && effectiveStatus === 'approved'" class="block mt-1 text-xs">
            Approved access valid until {{ formatDateTime(request.approved_expires_at) }}.
          </span>
        </AlertBanner>
      </section>

      <div class="grid gap-6 lg:grid-cols-5">
        <!-- Request Details & Governance Decisions -->
        <div class="lg:col-span-3 space-y-6">
          <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
            <h3 class="text-sm font-semibold text-slate-900">Submitted Research Details</h3>

            <dl class="grid gap-4 sm:grid-cols-3 text-sm border-b border-slate-100 pb-4">
              <div>
                <dt class="text-xs font-medium text-slate-500">Intended Purpose</dt>
                <dd class="mt-1 font-medium text-slate-900">
                  {{ purposeDetail?.label ?? request.intended_purpose }}
                </dd>
                <dd class="font-meta text-[11px] text-slate-500">{{ request.intended_purpose }}</dd>
              </div>
              <div>
                <dt class="text-xs font-medium text-slate-500">Requested Duration</dt>
                <dd class="mt-1 font-medium text-slate-900">
                  {{ formatDurationDays(request.duration_days) }}
                </dd>
              </div>
              <div>
                <dt class="text-xs font-medium text-slate-500">Ethics / IRB Reference</dt>
                <dd class="mt-1 font-meta text-xs font-medium text-slate-900">
                  {{ request.ethics_approval_ref || 'Not provided' }}
                </dd>
              </div>
            </dl>

            <div class="space-y-4 text-sm">
              <div>
                <h4 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
                  Project Summary
                </h4>
                <p class="mt-1 text-slate-700 whitespace-pre-line">{{ request.project_summary }}</p>
              </div>
              <div>
                <h4 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
                  Purpose Justification
                </h4>
                <p class="mt-1 text-slate-700 whitespace-pre-line">
                  {{ request.purpose_justification }}
                </p>
              </div>
              <div>
                <h4 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
                  Requested Information &amp; Scope
                </h4>
                <p class="mt-1 text-slate-700 whitespace-pre-line">
                  {{ request.requested_data_scope }}
                </p>
              </div>
            </div>
          </section>

          <!-- Decision Timeline -->
          <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
            <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
              <Clock class="h-4 w-4 text-brand-700" aria-hidden="true" />
              <span>Governance Review History</span>
            </div>

            <p v-if="decisions.length === 0" class="text-sm text-slate-500">
              No governance review decisions have been recorded yet.
            </p>

            <ol v-else class="divide-y divide-slate-100">
              <li v-for="decision in decisions" :key="decision.id" class="py-3 first:pt-1 last:pb-0">
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <StatusBadge :status="decision.decision_type" />
                  <span class="text-xs text-slate-500">{{ formatDateTime(decision.created_at) }}</span>
                </div>
                <p class="mt-1.5 text-sm text-slate-700">{{ decision.rationale }}</p>
              </li>
            </ol>
          </section>
        </div>

        <!-- Policy Evaluation Inspector -->
        <aside class="lg:col-span-2 space-y-4">
          <PolicyEvaluationCard
            :evaluation="latestEvaluation"
            title="Live Policy Evaluation"
            compact
          >
            <template #actions>
              <AppButton
                variant="secondary"
                size="sm"
                full-width
                :loading="runningAccessCheck"
                @click="handleRunAccessCheck"
              >
                <PlayCircle class="h-4 w-4" aria-hidden="true" />
                Verify Live Access Eligibility
              </AppButton>
            </template>
          </PolicyEvaluationCard>

          <section
            v-if="evaluations.length > 1"
            class="rounded-lg border border-slate-200 bg-white p-4 space-y-2.5"
          >
            <h4 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
              Recent Evaluation Runs ({{ evaluations.length }})
            </h4>
            <ul class="divide-y divide-slate-100 text-xs">
              <li
                v-for="item in evaluations.slice(0, 5)"
                :key="item.evaluation_id"
                class="flex items-center justify-between gap-2 py-2 first:pt-0 last:pb-0"
              >
                <div class="min-w-0">
                  <span class="font-meta text-slate-700">{{ item.context }}</span>
                  <span class="block text-[11px] text-slate-400">
                    {{ formatDateTime(item.evaluated_at) }}
                  </span>
                </div>
                <StatusBadge :status="item.decision" mono />
              </li>
            </ul>
          </section>

          <section
            v-if="request.approved_expires_at"
            class="rounded-lg border border-slate-200 bg-white p-4 space-y-1 text-xs"
          >
            <p class="font-semibold text-slate-900">Approval Expiry Window</p>
            <p class="text-slate-600">
              Approved access expires on
              <strong class="text-slate-900">{{ formatDate(request.approved_expires_at) }}</strong>
            </p>
          </section>
        </aside>
      </div>

      <ConfirmModal
        :open="withdrawModalOpen"
        title="Withdraw Pending Request"
        description="Withdrawing cancels this access request before governance review completes."
        confirm-label="Withdraw Request"
        confirm-variant="danger"
        :loading="withdrawing"
        @close="withdrawModalOpen = false"
        @confirm="handleConfirmWithdraw"
      >
        <div class="space-y-3">
          <AlertBanner v-if="withdrawError" variant="error">
            {{ withdrawError }}
          </AlertBanner>
          <div>
            <label for="withdraw-reason" class="block text-sm font-medium text-slate-700">
              Reason for withdrawal (optional)
            </label>
            <textarea
              id="withdraw-reason"
              v-model="withdrawReason"
              rows="2"
              placeholder="e.g., Updating study scope or obtaining IRB approval reference first."
              class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
            />
          </div>
        </div>
      </ConfirmModal>
    </template>
  </div>
</template>

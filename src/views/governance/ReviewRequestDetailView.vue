<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import {
  ArrowLeft,
  Ban,
  CheckCircle2,
  Clock,
  FileCheck2,
  FileText,
  PlayCircle,
  RefreshCw,
  Send,
  XCircle,
} from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import PolicyEvaluationCard from '@/components/domain/PolicyEvaluationCard.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { isConsentCurrentlyValid } from '@/lib/consentFilters'
import { getEffectiveRequestStatus } from '@/lib/requestFilters'
import { formatDate, formatDateTime, formatDurationDays, formatRole } from '@/lib/formatters'
import {
  getAccessRequestById,
  listRequestDecisions,
  listRequestPolicyEvaluations,
} from '@/services/requests.service'
import { getDatasetById, listResearchPurposes } from '@/services/datasets.service'
import { listConsentsForDataset } from '@/services/consents.service'
import { listOrganisationMembers } from '@/services/users.service'
import { evaluateAccessPolicy, toPolicyEvaluationResult } from '@/services/policy.service'
import {
  finalizeAccessRequest,
  recordReviewRecommendation,
  startRequestReview,
  type FinalDecisionAction,
  type RecommendationType,
} from '@/services/governance.service'
import type {
  AccessRequestRow,
  ConsentRecordRow,
  DatasetRow,
  PolicyEvaluationRow,
  ProfileRow,
  ResearchPurposeRow,
  ReviewDecisionRow,
} from '@/types/database'
import type { PolicyEvaluationResult } from '@/types/policy'

const route = useRoute()
const { canFinalApprove } = useAuth()
const toast = useToast()

const request = ref<AccessRequestRow | null>(null)
const dataset = ref<DatasetRow | null>(null)
const consents = ref<ConsentRecordRow[]>([])
const purposes = ref<ResearchPurposeRow[]>([])
const members = ref<ProfileRow[]>([])
const decisions = ref<ReviewDecisionRow[]>([])
const evaluations = ref<PolicyEvaluationResult[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Policy runner state
const evaluating = ref(false)
const startingReview = ref(false)

// Recommendation form
const recommendationType = ref<RecommendationType>('recommend_approve')
const recommendationRationale = ref('')
const submittingRecommendation = ref(false)
const recommendationError = ref<string | null>(null)

// Final decision form
const finalRationale = ref('')
const submittingFinal = ref(false)
const finalError = ref<string | null>(null)
const policyBlockedBanner = ref<string | null>(null)

const memberMap = computed(() => new Map(members.value.map((m) => [m.id, m])))
const purposeMap = computed(() => new Map(purposes.value.map((p) => [p.code, p])))

const requesterProfile = computed(() =>
  request.value ? (memberMap.value.get(request.value.requester_id) ?? null) : null,
)
const effectiveStatus = computed(() =>
  request.value ? getEffectiveRequestStatus(request.value) : 'pending',
)
const latestEvaluation = computed<PolicyEvaluationResult | null>(
  () => evaluations.value[0] ?? null,
)
const canReviewOrDecide = computed(
  () => request.value?.status === 'pending' || request.value?.status === 'under_review',
)
const canRevoke = computed(() => request.value?.status === 'approved' && canFinalApprove.value)

async function loadWorkspace() {
  const requestId = String(route.params.id ?? '')
  if (!requestId) {
    loading.value = false
    return
  }

  loading.value = true
  loadError.value = null
  policyBlockedBanner.value = null

  try {
    const [reqRow, purposeRows, memberRows] = await Promise.all([
      getAccessRequestById(requestId),
      listResearchPurposes(),
      listOrganisationMembers(),
    ])

    request.value = reqRow
    purposes.value = purposeRows
    members.value = memberRows

    if (reqRow) {
      const [dsRow, consentRows, decisionRows, evalRows] = await Promise.all([
        getDatasetById(reqRow.dataset_id),
        listConsentsForDataset(reqRow.dataset_id),
        listRequestDecisions(reqRow.id),
        listRequestPolicyEvaluations(reqRow.id),
      ])
      dataset.value = dsRow
      consents.value = consentRows
      decisions.value = decisionRows
      evaluations.value = (evalRows as PolicyEvaluationRow[]).map(toPolicyEvaluationResult)
    }
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load review workspace.'
  } finally {
    loading.value = false
  }
}

async function handleStartReview() {
  if (!request.value) return
  startingReview.value = true
  try {
    const updated = await startRequestReview(request.value.id)
    request.value = updated
    const evalRows = await listRequestPolicyEvaluations(updated.id)
    evaluations.value = (evalRows as PolicyEvaluationRow[]).map(toPolicyEvaluationResult)
    toast.info('Review started', 'Request status moved to Under Review with fresh policy check.')
  } catch (err) {
    toast.error('Unable to start review', err instanceof Error ? err.message : 'Unexpected error.')
  } finally {
    startingReview.value = false
  }
}

async function handleRunPolicyCheck(context: 'review_check' | 'access_check') {
  if (!request.value) return
  evaluating.value = true
  policyBlockedBanner.value = null
  try {
    const result = await evaluateAccessPolicy(request.value.id, context)
    evaluations.value = [result, ...evaluations.value]
    if (result.decision === 'ALLOW') {
      toast.success(
        context === 'access_check' ? 'Simulated Access Check: ALLOW' : 'Policy Check: ALLOW',
        result.reason,
      )
    } else {
      toast.warning(
        context === 'access_check' ? 'Simulated Access Check: DENY' : 'Policy Check: DENY',
        result.reason,
      )
    }
  } catch (err) {
    toast.error('Policy evaluation failed', err instanceof Error ? err.message : 'Unexpected error.')
  } finally {
    evaluating.value = false
  }
}

async function handleSubmitRecommendation() {
  if (!request.value) return
  recommendationError.value = null

  if (recommendationRationale.value.trim().length < 10) {
    recommendationError.value = 'Provide a written rationale of at least 10 characters.'
    return
  }

  submittingRecommendation.value = true
  try {
    const created = await recordReviewRecommendation({
      requestId: request.value.id,
      decisionType: recommendationType.value,
      rationale: recommendationRationale.value,
    })
    decisions.value = [created, ...decisions.value]
    if (request.value.status === 'pending') {
      request.value = { ...request.value, status: 'under_review' }
    }
    const evalRows = await listRequestPolicyEvaluations(request.value.id)
    evaluations.value = (evalRows as PolicyEvaluationRow[]).map(toPolicyEvaluationResult)
    recommendationRationale.value = ''
    toast.success('Recommendation recorded', 'Your governance review recommendation has been logged.')
  } catch (err) {
    recommendationError.value =
      err instanceof Error ? err.message : 'Unable to record recommendation.'
  } finally {
    submittingRecommendation.value = false
  }
}

async function handleFinalize(action: FinalDecisionAction) {
  if (!request.value) return
  finalError.value = null
  policyBlockedBanner.value = null

  if (finalRationale.value.trim().length < 10) {
    finalError.value = 'Provide a clear written decision rationale of at least 10 characters.'
    return
  }

  submittingFinal.value = true
  try {
    const result = await finalizeAccessRequest({
      requestId: request.value.id,
      action,
      rationale: finalRationale.value,
    })

    evaluations.value = [result.evaluation, ...evaluations.value]

    if (result.blocked_by_policy || !result.applied) {
      policyBlockedBanner.value = result.message
      toast.error('Approval blocked by CPBAC Policy Engine', result.message)
      return
    }

    request.value = result.request
    if (result.decision) {
      decisions.value = [result.decision, ...decisions.value]
    }
    finalRationale.value = ''

    if (action === 'approved') {
      toast.success('Request approved', 'Policy gate passed and governance approval recorded.')
    } else if (action === 'rejected') {
      toast.info('Request rejected', 'Rejection decision and rationale have been logged.')
    } else {
      toast.warning('Access revoked', 'Previously approved access has been revoked.')
    }
  } catch (err) {
    finalError.value = err instanceof Error ? err.message : 'Unable to finalize governance decision.'
  } finally {
    submittingFinal.value = false
  }
}

onMounted(() => {
  void loadWorkspace()
})
</script>

<template>
  <div class="space-y-6">
    <div>
      <RouterLink
        to="/governance/requests"
        class="inline-flex items-center gap-1.5 text-sm font-medium text-slate-600 hover:text-slate-900"
      >
        <ArrowLeft class="h-4 w-4" aria-hidden="true" />
        Back to Review Queue
      </RouterLink>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Unable to load request">
      {{ loadError }}
    </AlertBanner>

    <div v-if="loading" class="rounded-lg border border-slate-200 bg-white p-6 space-y-4">
      <div class="h-6 w-1/2 animate-pulse rounded bg-slate-200" />
      <div class="h-4 w-full animate-pulse rounded bg-slate-100" />
    </div>

    <EmptyState
      v-else-if="!request"
      :icon="FileText"
      title="Access request not found"
      description="This request does not exist in your organisation."
    >
      <template #action>
        <RouterLink to="/governance/requests">
          <AppButton variant="secondary" size="sm">Return to Review Queue</AppButton>
        </RouterLink>
      </template>
    </EmptyState>

    <template v-else>
      <!-- Request Header -->
      <section class="rounded-lg border border-slate-200 bg-white p-6">
        <div class="flex flex-wrap items-start justify-between gap-4">
          <div class="space-y-2">
            <div class="flex flex-wrap items-center gap-2">
              <StatusBadge :status="effectiveStatus" />
              <StatusBadge v-if="dataset" :status="dataset.sensitivity_level" />
              <span class="font-meta text-xs text-slate-500">ID: {{ request.id.slice(0, 8) }}</span>
            </div>
            <h2 class="text-xl font-semibold text-slate-900">{{ request.project_title }}</h2>
            <p class="text-sm text-slate-600">
              Requested by
              <strong class="font-medium text-slate-900">
                {{ requesterProfile?.full_name ?? 'Researcher' }}
              </strong>
              <span v-if="requesterProfile?.affiliation"> ({{ requesterProfile.affiliation }})</span>
              · {{ requesterProfile?.email }} · Submitted {{ formatDateTime(request.created_at) }}
            </p>
          </div>

          <div class="flex flex-wrap items-center gap-2">
            <AppButton
              v-if="request.status === 'pending'"
              variant="secondary"
              size="sm"
              :loading="startingReview"
              @click="handleStartReview"
            >
              Start Review
            </AppButton>
            <AppButton
              variant="secondary"
              size="sm"
              :loading="evaluating"
              @click="handleRunPolicyCheck('access_check')"
            >
              <PlayCircle class="h-4 w-4" aria-hidden="true" />
              Simulated Access Check
            </AppButton>
          </div>
        </div>

        <AlertBanner
          v-if="request.decision_summary"
          :variant="
            effectiveStatus === 'approved'
              ? 'success'
              : effectiveStatus === 'rejected' || effectiveStatus === 'revoked'
                ? 'error'
                : 'info'
          "
          title="Recorded Governance Outcome"
          class="mt-5"
        >
          {{ request.decision_summary }}
          <span v-if="request.approved_expires_at && effectiveStatus === 'approved'" class="block mt-1 text-xs">
            Approved window expires {{ formatDateTime(request.approved_expires_at) }}.
          </span>
        </AlertBanner>
      </section>

      <!-- Split Governance Review Workspace -->
      <div class="grid gap-6 lg:grid-cols-12">
        <!-- Left 7 cols: Proposal + Linked Consents + History -->
        <div class="lg:col-span-7 space-y-6">
          <!-- Proposal & Dataset Comparison -->
          <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-4">
            <h3 class="text-sm font-semibold text-slate-900">Research Purpose &amp; Scope</h3>

            <dl class="grid gap-4 sm:grid-cols-2 text-sm border-b border-slate-100 pb-4">
              <div>
                <dt class="text-xs font-medium text-slate-500">Target Dataset</dt>
                <dd class="mt-1 font-medium text-slate-900">{{ dataset?.name ?? 'Unknown' }}</dd>
                <dd v-if="dataset" class="text-xs text-slate-500">
                  Owner: {{ dataset.data_owner }} · Status: {{ dataset.status }}
                </dd>
              </div>
              <div>
                <dt class="text-xs font-medium text-slate-500">Intended Purpose</dt>
                <dd class="mt-1 font-medium text-slate-900">
                  {{ purposeMap.get(request.intended_purpose)?.label ?? request.intended_purpose }}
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
                <dt class="text-xs font-medium text-slate-500">IRB / Ethics Approval Ref</dt>
                <dd class="mt-1 font-meta text-xs font-medium text-slate-900">
                  {{ request.ethics_approval_ref || 'None supplied' }}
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
                  Requested Information
                </h4>
                <p class="mt-1 text-slate-700 whitespace-pre-line">
                  {{ request.requested_data_scope }}
                </p>
              </div>
            </div>
          </section>

          <!-- Linked Consent Records -->
          <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
            <div class="flex items-center justify-between gap-2">
              <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
                <FileCheck2 class="h-4 w-4 text-brand-700" aria-hidden="true" />
                <span>Applicable Consent Records ({{ consents.length }})</span>
              </div>
              <RouterLink
                to="/governance/consents"
                class="text-xs font-medium text-brand-700 hover:underline"
              >
                Manage Consents
              </RouterLink>
            </div>

            <AlertBanner
              v-if="consents.length === 0"
              variant="error"
              title="No consent records linked to this dataset"
            >
              At least one active, un-withdrawn consent record permitting the requested purpose is
              required before approval can succeed.
            </AlertBanner>

            <ul v-else class="space-y-3">
              <li
                v-for="cr in consents"
                :key="cr.id"
                class="rounded-md border border-slate-200 p-3.5 text-xs space-y-2"
              >
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <span class="font-meta font-semibold text-slate-900">
                    {{ cr.consent_reference }}
                  </span>
                  <div class="flex items-center gap-1.5">
                    <StatusBadge :status="cr.status" />
                    <StatusBadge :status="cr.withdrawal_status" />
                    <StatusBadge
                      v-if="isConsentCurrentlyValid(cr)"
                      status="active"
                      label="Effective Now"
                      tone="success"
                    />
                  </div>
                </div>

                <div class="flex flex-wrap gap-1">
                  <span
                    v-for="code in cr.permitted_purposes"
                    :key="`p-${code}`"
                    :class="[
                      'rounded px-1.5 py-0.5 text-[11px] font-medium border',
                      code === request.intended_purpose
                        ? 'bg-emerald-100 border-emerald-300 text-emerald-900'
                        : 'bg-slate-50 border-slate-200 text-slate-700',
                    ]"
                  >
                    {{ purposeMap.get(code)?.label ?? code }}
                  </span>
                  <span
                    v-for="code in cr.prohibited_purposes"
                    :key="`x-${code}`"
                    class="rounded bg-rose-50 border border-rose-200 px-1.5 py-0.5 text-[11px] font-medium text-rose-800"
                  >
                    Prohibited: {{ purposeMap.get(code)?.label ?? code }}
                  </span>
                </div>

                <div class="flex flex-wrap gap-x-4 gap-y-1 text-slate-600">
                  <span>Effective: {{ formatDate(cr.effective_date) }}</span>
                  <span>Expiry: {{ cr.expiry_date ? formatDate(cr.expiry_date) : 'None' }}</span>
                  <span v-if="cr.max_duration_days">
                    Max duration: {{ formatDurationDays(cr.max_duration_days) }}
                  </span>
                  <span v-if="cr.requires_ethics_approval" class="font-medium text-amber-800">
                    Ethics ref required
                  </span>
                </div>

                <p v-if="cr.restrictions_summary" class="text-slate-600">
                  {{ cr.restrictions_summary }}
                </p>
                <p v-if="cr.withdrawal_reason" class="font-medium text-rose-700">
                  Withdrawal note: {{ cr.withdrawal_reason }}
                </p>
              </li>
            </ul>
          </section>

          <!-- Decision & Recommendation Timeline -->
          <section class="rounded-lg border border-slate-200 bg-white p-5 space-y-3">
            <div class="flex items-center gap-2 text-sm font-semibold text-slate-900">
              <Clock class="h-4 w-4 text-brand-700" aria-hidden="true" />
              <span>Decision &amp; Recommendation History</span>
            </div>

            <p v-if="decisions.length === 0" class="text-sm text-slate-500">
              No recommendations or formal decisions recorded yet.
            </p>

            <ol v-else class="divide-y divide-slate-100">
              <li v-for="item in decisions" :key="item.id" class="py-3 first:pt-1 last:pb-0">
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <div class="flex items-center gap-2">
                    <StatusBadge :status="item.decision_type" />
                    <span class="text-xs font-medium text-slate-800">
                      {{ memberMap.get(item.reviewer_id)?.full_name ?? 'Reviewer' }}
                    </span>
                    <span v-if="memberMap.get(item.reviewer_id)" class="text-[11px] text-slate-400">
                      ({{ formatRole(memberMap.get(item.reviewer_id)!.role) }})
                    </span>
                  </div>
                  <span class="text-xs text-slate-500">{{ formatDateTime(item.created_at) }}</span>
                </div>
                <p class="mt-1.5 text-sm text-slate-700">{{ item.rationale }}</p>
              </li>
            </ol>
          </section>
        </div>

        <!-- Right 5 cols: Policy Inspector + Recommendations + Final Decision -->
        <aside class="lg:col-span-5 space-y-6">
          <PolicyEvaluationCard :evaluation="latestEvaluation" title="Policy Evaluation Inspector">
            <template #actions>
              <AppButton
                variant="secondary"
                size="sm"
                :loading="evaluating"
                @click="handleRunPolicyCheck('review_check')"
              >
                <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
                Re-run Review Check
              </AppButton>
              <AppButton
                variant="secondary"
                size="sm"
                :loading="evaluating"
                @click="handleRunPolicyCheck('access_check')"
              >
                <PlayCircle class="h-3.5 w-3.5" aria-hidden="true" />
                Simulated Access Check
              </AppButton>
            </template>
          </PolicyEvaluationCard>

          <!-- Final Governance Decision (Org Admin or Authorised Reviewer) -->
          <section
            v-if="canReviewOrDecide || canRevoke"
            class="rounded-lg border border-slate-200 bg-white p-5 space-y-4"
          >
            <div>
              <h3 class="text-sm font-semibold text-slate-900">
                {{ canRevoke ? 'Revoke Approved Access' : 'Final Governance Decision' }}
              </h3>
              <p class="mt-0.5 text-xs text-slate-500">
                Approvals are server-gated by <span class="font-meta">cpbac-v1.0.0</span>; any
                blocking consent or purpose conflict prevents approval in PostgreSQL.
              </p>
            </div>

            <AlertBanner
              v-if="!canFinalApprove"
              variant="info"
              title="Recommendation-Only Authority"
            >
              Your reviewer account is configured for recommendations only. An Organisation
              Administrator (or a reviewer granted final approval authority) must record the final
              Approve / Reject decision.
            </AlertBanner>

            <template v-else>
              <AlertBanner
                v-if="policyBlockedBanner"
                variant="error"
                title="Approval Blocked by Policy Engine"
              >
                {{ policyBlockedBanner }}
              </AlertBanner>

              <AlertBanner v-if="finalError" variant="warning">
                {{ finalError }}
              </AlertBanner>

              <div>
                <label for="final-rationale" class="block text-sm font-medium text-slate-700">
                  Decision reason (shared with requester &amp; audited)
                  <span class="text-rose-600">*</span>
                </label>
                <textarea
                  id="final-rationale"
                  v-model="finalRationale"
                  rows="3"
                  placeholder="Provide clear governance justification referencing consent conditions and research purpose (minimum 10 characters)."
                  class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
                />
              </div>

              <div v-if="canReviewOrDecide" class="flex flex-wrap gap-2">
                <AppButton
                  variant="primary"
                  size="sm"
                  :loading="submittingFinal"
                  @click="handleFinalize('approved')"
                >
                  <CheckCircle2 class="h-4 w-4" aria-hidden="true" />
                  Approve Request
                </AppButton>
                <AppButton
                  variant="danger"
                  size="sm"
                  :loading="submittingFinal"
                  @click="handleFinalize('rejected')"
                >
                  <XCircle class="h-4 w-4" aria-hidden="true" />
                  Reject Request
                </AppButton>
              </div>

              <div v-else-if="canRevoke" class="flex flex-wrap gap-2">
                <AppButton
                  variant="danger"
                  size="sm"
                  :loading="submittingFinal"
                  @click="handleFinalize('revoked')"
                >
                  <Ban class="h-4 w-4" aria-hidden="true" />
                  Revoke Approved Access
                </AppButton>
              </div>
            </template>
          </section>

          <!-- Reviewer Recommendation Form -->
          <section
            v-if="canReviewOrDecide"
            class="rounded-lg border border-slate-200 bg-white p-5 space-y-4"
          >
            <div>
              <h3 class="text-sm font-semibold text-slate-900">Record Reviewer Recommendation</h3>
              <p class="mt-0.5 text-xs text-slate-500">
                Attach a formal review recommendation linked to the latest policy evaluation.
              </p>
            </div>

            <AlertBanner v-if="recommendationError" variant="warning">
              {{ recommendationError }}
            </AlertBanner>

            <form class="space-y-3" novalidate @submit.prevent="handleSubmitRecommendation">
              <div>
                <label for="rec-type" class="block text-sm font-medium text-slate-700">
                  Recommendation
                </label>
                <select
                  id="rec-type"
                  v-model="recommendationType"
                  class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
                >
                  <option value="recommend_approve">Recommend Approval</option>
                  <option value="recommend_reject">Recommend Rejection</option>
                  <option value="request_changes">Request Changes / Clarification</option>
                </select>
              </div>

              <div>
                <label for="rec-rationale" class="block text-sm font-medium text-slate-700">
                  Review notes <span class="text-rose-600">*</span>
                </label>
                <textarea
                  id="rec-rationale"
                  v-model="recommendationRationale"
                  rows="3"
                  placeholder="Summarise your consent and ethics assessment (minimum 10 characters)."
                  class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
                />
              </div>

              <AppButton
                type="submit"
                variant="secondary"
                size="sm"
                :loading="submittingRecommendation"
              >
                <Send class="h-3.5 w-3.5" aria-hidden="true" />
                Submit Recommendation
              </AppButton>
            </form>
          </section>
        </aside>
      </div>
    </template>
  </div>
</template>

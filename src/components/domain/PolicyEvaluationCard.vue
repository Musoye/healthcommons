<script setup lang="ts">
import { computed } from 'vue'
import { CheckCircle2, ShieldAlert, ShieldCheck, XCircle } from 'lucide-vue-next'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import { formatDateTime } from '@/lib/formatters'
import type { PolicyEvaluationContext, PolicyEvaluationResult } from '@/types/policy'

const props = withDefaults(
  defineProps<{
    evaluation: PolicyEvaluationResult | null
    title?: string
    compact?: boolean
  }>(),
  {
    title: 'Policy Evaluation Inspector',
    compact: false,
  },
)

const contextLabels: Record<PolicyEvaluationContext, string> = {
  pre_check: 'Submission Pre-Check',
  review_check: 'Governance Review Check',
  approval_gate: 'Approval Gate Enforcement',
  access_check: 'Live Simulated Access Check',
}

const contextLabel = computed(() =>
  props.evaluation ? (contextLabels[props.evaluation.context] ?? props.evaluation.context) : '',
)
</script>

<template>
  <section class="rounded-lg border border-slate-200 bg-white overflow-hidden">
    <div class="flex flex-wrap items-center justify-between gap-2 border-b border-slate-200 bg-slate-50 px-5 py-3.5">
      <div class="flex items-center gap-2">
        <ShieldCheck
          v-if="!evaluation || evaluation.decision === 'ALLOW'"
          class="h-4 w-4 text-brand-700 shrink-0"
          aria-hidden="true"
        />
        <ShieldAlert
          v-else
          class="h-4 w-4 text-rose-700 shrink-0"
          aria-hidden="true"
        />
        <h3 class="text-sm font-semibold text-slate-900">{{ title }}</h3>
      </div>

      <div v-if="evaluation" class="flex items-center gap-2">
        <span class="rounded bg-slate-200/70 px-2 py-0.5 font-meta text-[11px] font-medium text-slate-700">
          {{ evaluation.policy_version }}
        </span>
        <StatusBadge :status="evaluation.decision" mono />
      </div>
    </div>

    <div class="p-5 space-y-4">
      <div v-if="!evaluation" class="text-sm text-slate-500">
        No policy evaluation has been recorded for this request yet.
      </div>

      <template v-else>
        <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500">
          <span>
            Context: <strong class="font-medium text-slate-800">{{ contextLabel }}</strong>
          </span>
          <span class="font-meta">{{ formatDateTime(evaluation.evaluated_at) }}</span>
        </div>

        <AlertBanner
          :variant="evaluation.decision === 'ALLOW' ? 'success' : 'error'"
          :title="evaluation.decision === 'ALLOW' ? 'Policy Decision: ALLOW' : 'Policy Decision: DENY'"
        >
          {{ evaluation.reason }}
        </AlertBanner>

        <!-- Failed conditions (shown first for immediate clarity) -->
        <div v-if="evaluation.failed_conditions.length > 0" class="space-y-2">
          <p class="text-xs font-semibold uppercase tracking-wide text-rose-700">
            Failed Conditions ({{ evaluation.failed_conditions.length }})
          </p>
          <ul class="space-y-2">
            <li
              v-for="cond in evaluation.failed_conditions"
              :key="cond.code"
              class="flex items-start gap-2.5 rounded-md border border-rose-200 bg-rose-50/50 p-3 text-xs"
            >
              <XCircle class="h-4 w-4 text-rose-600 shrink-0 mt-0.5" aria-hidden="true" />
              <div class="min-w-0">
                <div class="flex flex-wrap items-center gap-2">
                  <span class="font-semibold text-rose-950">{{ cond.name }}</span>
                  <span class="font-meta text-[11px] text-rose-700">{{ cond.code }}</span>
                </div>
                <p class="mt-0.5 text-rose-900/90">{{ cond.detail }}</p>
              </div>
            </li>
          </ul>
        </div>

        <!-- Passed conditions -->
        <div v-if="evaluation.passed_conditions.length > 0" class="space-y-2">
          <p class="text-xs font-semibold uppercase tracking-wide text-emerald-700">
            Passed Conditions ({{ evaluation.passed_conditions.length }})
          </p>
          <ul :class="compact ? 'space-y-1.5' : 'space-y-2'">
            <li
              v-for="cond in evaluation.passed_conditions"
              :key="cond.code"
              class="flex items-start gap-2.5 rounded-md border border-slate-200 bg-slate-50/60 p-2.5 text-xs"
            >
              <CheckCircle2 class="h-4 w-4 text-emerald-600 shrink-0 mt-0.5" aria-hidden="true" />
              <div class="min-w-0">
                <div class="flex flex-wrap items-center gap-2">
                  <span class="font-medium text-slate-900">{{ cond.name }}</span>
                  <span class="font-meta text-[11px] text-slate-500">{{ cond.code }}</span>
                </div>
                <p v-if="!compact" class="mt-0.5 text-slate-600">{{ cond.detail }}</p>
              </div>
            </li>
          </ul>
        </div>
      </template>

      <div v-if="$slots.actions" class="border-t border-slate-100 pt-3 flex flex-wrap gap-2">
        <slot name="actions" />
      </div>
    </div>
  </section>
</template>

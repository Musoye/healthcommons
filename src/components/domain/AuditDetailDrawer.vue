<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted } from 'vue'
import { Lock, X } from 'lucide-vue-next'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import {
  formatAuditAction,
  formatEntityType,
  getAuditActionTone,
} from '@/lib/auditHelpers'
import { formatDateTime } from '@/lib/formatters'
import type { AuditLogRow, ProfileRow } from '@/types/database'

const props = defineProps<{
  entry: AuditLogRow | null
  actor?: ProfileRow | null
}>()

const emit = defineEmits<{
  close: []
}>()

const formattedJson = computed(() =>
  props.entry ? JSON.stringify(props.entry.details ?? {}, null, 2) : '',
)

const detailEntries = computed(() => {
  if (!props.entry?.details) return []
  return Object.entries(props.entry.details)
})

function formatDetailValue(val: unknown): string {
  if (val === null || val === undefined) return '—'
  if (Array.isArray(val)) return val.length > 0 ? val.join(', ') : '—'
  if (typeof val === 'object') return JSON.stringify(val)
  return String(val)
}

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'Escape' && props.entry) {
    emit('close')
  }
}

onMounted(() => window.addEventListener('keydown', onKeydown))
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <Teleport to="body">
    <div
      v-if="entry"
      class="fixed inset-0 z-50 flex justify-end bg-slate-900/40"
      role="dialog"
      aria-modal="true"
      aria-labelledby="audit-drawer-title"
      @click.self="emit('close')"
    >
      <div class="flex h-full w-full max-w-xl flex-col bg-white shadow-2xl border-l border-slate-200">
        <!-- Header -->
        <div class="flex items-start justify-between gap-4 border-b border-slate-200 px-6 py-4">
          <div class="space-y-1.5 min-w-0">
            <div class="flex flex-wrap items-center gap-2">
              <StatusBadge
                :status="entry.action"
                :label="formatAuditAction(entry.action)"
                :tone="getAuditActionTone(entry.action)"
              />
              <span class="font-meta text-xs text-slate-500">{{ entry.action }}</span>
            </div>
            <h2 id="audit-drawer-title" class="text-base font-semibold text-slate-900">
              Immutable Audit Record
            </h2>
          </div>
          <button
            type="button"
            class="rounded p-1.5 text-slate-400 hover:bg-slate-100 hover:text-slate-600 cursor-pointer"
            aria-label="Close audit detail drawer"
            @click="emit('close')"
          >
            <X class="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <!-- Body -->
        <div class="flex-1 overflow-y-auto px-6 py-5 space-y-6">
          <section class="rounded-md border border-slate-200 bg-slate-50 p-4 text-sm text-slate-800">
            {{ entry.summary }}
          </section>

          <dl class="grid gap-4 sm:grid-cols-2 text-xs">
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">Timestamp</dt>
              <dd class="mt-1 font-meta text-slate-900">{{ formatDateTime(entry.created_at) }}</dd>
            </div>
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">Audit Record ID</dt>
              <dd class="mt-1 font-meta text-slate-700 break-all">{{ entry.id }}</dd>
            </div>
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">Actor</dt>
              <dd class="mt-1 font-medium text-slate-900">
                {{ actor?.full_name ?? (entry.actor_id ? 'Organisation Member' : 'System Seed') }}
              </dd>
              <dd v-if="actor?.email" class="text-slate-500">{{ actor.email }}</dd>
            </div>
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">
                Actor Role (Captured at Event)
              </dt>
              <dd class="mt-1 font-meta text-slate-800">{{ entry.actor_role }}</dd>
            </div>
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">Entity Type</dt>
              <dd class="mt-1 font-medium text-slate-900">
                {{ formatEntityType(entry.entity_type) }}
              </dd>
            </div>
            <div>
              <dt class="font-medium uppercase tracking-wide text-slate-500">Entity ID</dt>
              <dd class="mt-1 font-meta text-slate-700 break-all">{{ entry.entity_id }}</dd>
            </div>
          </dl>

          <section v-if="detailEntries.length > 0" class="space-y-2.5">
            <h3 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
              Decision &amp; Event Attributes
            </h3>
            <div class="rounded-md border border-slate-200 divide-y divide-slate-100 text-xs">
              <div
                v-for="[key, value] in detailEntries"
                :key="key"
                class="grid grid-cols-3 gap-3 px-3.5 py-2.5"
              >
                <span class="font-meta text-slate-500 break-words">{{ key }}</span>
                <span class="col-span-2 text-slate-800 break-words">
                  {{ formatDetailValue(value) }}
                </span>
              </div>
            </div>
          </section>

          <section class="space-y-2">
            <h3 class="text-xs font-semibold uppercase tracking-wide text-slate-500">
              Raw JSON Payload
            </h3>
            <pre
              class="overflow-x-auto rounded-md border border-slate-200 bg-slate-900 p-3.5 font-meta text-[11px] leading-relaxed text-slate-100"
            >{{ formattedJson }}</pre>
          </section>
        </div>

        <!-- Footer -->
        <div class="flex items-center gap-2 border-t border-slate-200 bg-slate-50 px-6 py-3 text-xs text-slate-600">
          <Lock class="h-3.5 w-3.5 text-brand-700 shrink-0" aria-hidden="true" />
          <span>
            Append-only ledger record — updates and deletions are blocked by PostgreSQL privileges
            and trigger enforcement.
          </span>
        </div>
      </div>
    </div>
  </Teleport>
</template>

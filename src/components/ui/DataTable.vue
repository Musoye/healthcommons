<script setup lang="ts" generic="T extends Record<string, any>">
import type { TableColumn } from '@/types/ui'
import EmptyState from './EmptyState.vue'

withDefaults(
  defineProps<{
    columns: TableColumn<T>[]
    rows: T[]
    rowKey?: keyof T | ((row: T, index: number) => string | number)
    loading?: boolean
    skeletonRows?: number
    emptyTitle?: string
    emptyDescription?: string
  }>(),
  {
    rowKey: 'id' as keyof T,
    loading: false,
    skeletonRows: 4,
    emptyTitle: 'No records found',
    emptyDescription: 'There are currently no items matching your criteria.',
  },
)

function getRowKey(row: T, index: number, keyProp: keyof T | ((row: T, index: number) => string | number)): string | number {
  if (typeof keyProp === 'function') return keyProp(row, index)
  const val = row[keyProp]
  return typeof val === 'string' || typeof val === 'number' ? val : index
}

function alignClass(align?: 'left' | 'center' | 'right'): string {
  if (align === 'right') return 'text-right'
  if (align === 'center') return 'text-center'
  return 'text-left'
}
</script>

<template>
  <div class="overflow-hidden rounded-lg border border-slate-200 bg-white">
    <div v-if="!loading && rows.length === 0" class="p-4">
      <slot name="empty">
        <EmptyState :title="emptyTitle" :description="emptyDescription" />
      </slot>
    </div>

    <div v-else class="overflow-x-auto">
      <table class="min-w-full divide-y divide-slate-200 text-sm">
        <thead class="bg-slate-50">
          <tr>
            <th
              v-for="col in columns"
              :key="col.key"
              scope="col"
              :class="[
                'px-4 py-3 text-xs font-semibold uppercase tracking-wider text-slate-600 whitespace-nowrap',
                alignClass(col.align),
                col.widthClass ?? '',
              ]"
            >
              {{ col.label }}
            </th>
          </tr>
        </thead>

        <tbody v-if="loading" class="divide-y divide-slate-100 bg-white">
          <tr v-for="n in skeletonRows" :key="n">
            <td v-for="col in columns" :key="col.key" class="px-4 py-3.5">
              <div class="h-4 w-3/4 animate-pulse rounded bg-slate-200" />
            </td>
          </tr>
        </tbody>

        <tbody v-else class="divide-y divide-slate-100 bg-white">
          <tr
            v-for="(row, index) in rows"
            :key="getRowKey(row, index, rowKey)"
            class="hover:bg-slate-50/75 transition-colors"
          >
            <td
              v-for="col in columns"
              :key="col.key"
              :class="['px-4 py-3.5 text-slate-700 align-top', alignClass(col.align), col.cellClass ?? '']"
            >
              <slot :name="`cell-${col.key}`" :row="row" :value="col.accessor ? col.accessor(row) : row[col.key]">
                {{ col.accessor ? col.accessor(row) : (row[col.key] ?? '—') }}
              </slot>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

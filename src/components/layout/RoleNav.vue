<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import type { Component } from 'vue'
import {
  ClipboardCheck,
  Database,
  FileCheck2,
  FileText,
  History,
  LayoutDashboard,
  Palette,
  ShieldCheck,
  UserCircle2,
  Users,
} from 'lucide-vue-next'
import type { UserRole } from '@/types/ui'

interface NavItem {
  label: string
  to: string
  icon: Component
  badge?: string
}

const props = defineProps<{
  role: UserRole
}>()

const emit = defineEmits<{
  navigate: []
}>()

const route = useRoute()

const workspaceNavItems = computed<NavItem[]>(() => {
  if (props.role === 'researcher') {
    return [
      { label: 'Researcher Dashboard', to: '/researcher', icon: LayoutDashboard },
      { label: 'Dataset Catalogue', to: '/datasets', icon: Database },
      { label: 'My Access Requests', to: '/requests', icon: FileText },
    ]
  }

  const items: NavItem[] = [
    { label: 'Governance Dashboard', to: '/governance', icon: LayoutDashboard },
    { label: 'Review Queue', to: '/governance/requests', icon: ClipboardCheck },
    { label: 'Dataset Registry', to: '/governance/datasets', icon: Database },
    { label: 'Consent Records', to: '/governance/consents', icon: FileCheck2 },
    { label: 'Audit History', to: '/governance/audit', icon: History },
  ]

  if (props.role === 'org_admin') {
    items.push({ label: 'Team & Roles', to: '/governance/users', icon: Users })
  }

  return items
})

const utilityNavItems: NavItem[] = [
  { label: 'Account & Profile', to: '/profile', icon: UserCircle2 },
  { label: 'Design System', to: '/design-system', icon: Palette },
]

function isActive(to: string): boolean {
  if (to === '/researcher' || to === '/governance' || to === '/profile' || to === '/design-system') {
    return route.path === to
  }
  return route.path === to || route.path.startsWith(`${to}/`)
}
</script>

<template>
  <nav class="flex flex-1 flex-col justify-between gap-6 px-3 py-4" aria-label="Primary navigation">
    <div class="space-y-1">
      <p class="px-3 pb-1 text-[11px] font-semibold uppercase tracking-wider text-slate-400">
        {{ role === 'researcher' ? 'Researcher Workspace' : 'Governance Workspace' }}
      </p>
      <RouterLink
        v-for="item in workspaceNavItems"
        :key="item.to"
        :to="item.to"
        :class="[
          'flex items-center gap-3 rounded-md px-3 py-2 text-sm font-medium transition-colors',
          isActive(item.to)
            ? 'bg-brand-50 text-brand-800 border border-brand-200/80'
            : 'text-slate-700 hover:bg-slate-100 hover:text-slate-900 border border-transparent',
        ]"
        @click="emit('navigate')"
      >
        <component
          :is="item.icon"
          :class="['h-4 w-4 shrink-0', isActive(item.to) ? 'text-brand-700' : 'text-slate-500']"
          aria-hidden="true"
        />
        <span class="truncate">{{ item.label }}</span>
      </RouterLink>
    </div>

    <div class="space-y-1 border-t border-slate-200 pt-4">
      <p class="px-3 pb-1 text-[11px] font-semibold uppercase tracking-wider text-slate-400">
        System
      </p>
      <RouterLink
        v-for="item in utilityNavItems"
        :key="item.to"
        :to="item.to"
        :class="[
          'flex items-center gap-3 rounded-md px-3 py-2 text-sm font-medium transition-colors',
          isActive(item.to)
            ? 'bg-brand-50 text-brand-800 border border-brand-200/80'
            : 'text-slate-600 hover:bg-slate-100 hover:text-slate-900 border border-transparent',
        ]"
        @click="emit('navigate')"
      >
        <component
          :is="item.icon"
          :class="['h-4 w-4 shrink-0', isActive(item.to) ? 'text-brand-700' : 'text-slate-500']"
          aria-hidden="true"
        />
        <span class="truncate">{{ item.label }}</span>
      </RouterLink>

      <div class="mt-4 rounded-md border border-slate-200 bg-slate-50 px-3 py-2.5 text-xs text-slate-600">
        <div class="flex items-center gap-1.5 font-semibold text-slate-800">
          <ShieldCheck class="h-3.5 w-3.5 text-brand-700 shrink-0" aria-hidden="true" />
          <span>Policy Engine</span>
        </div>
        <p class="mt-1 font-meta text-[11px] text-emerald-700">cpbac-v1.0.0 · Active</p>
      </div>
    </div>
  </nav>
</template>

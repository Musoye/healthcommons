<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RefreshCw, Shield, UserCog } from 'lucide-vue-next'
import AppButton from '@/components/ui/AppButton.vue'
import AlertBanner from '@/components/ui/AlertBanner.vue'
import StatusBadge from '@/components/ui/StatusBadge.vue'
import DataTable from '@/components/ui/DataTable.vue'
import ConfirmModal from '@/components/ui/ConfirmModal.vue'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { listOrganisationMembers, updateMemberGovernanceRole } from '@/services/users.service'
import { formatDate, formatRole } from '@/lib/formatters'
import type { ProfileRow } from '@/types/database'
import type { TableColumn, UserRole } from '@/types/ui'

const { profile: currentProfile, refreshProfile } = useAuth()
const toast = useToast()

const members = ref<ProfileRow[]>([])
const loading = ref(true)
const loadError = ref<string | null>(null)

// Role-edit modal state
const editingMember = ref<ProfileRow | null>(null)
const selectedRole = ref<UserRole>('researcher')
const selectedCanApprove = ref(false)
const savingRole = ref(false)
const modalError = ref<string | null>(null)

const columns: TableColumn<ProfileRow>[] = [
  { key: 'full_name', label: 'Member' },
  { key: 'affiliation', label: 'Affiliation' },
  { key: 'role', label: 'Role' },
  { key: 'can_final_approve', label: 'Approval Authority' },
  { key: 'account_status', label: 'Status' },
  { key: 'created_at', label: 'Joined' },
  { key: 'actions', label: 'Actions', align: 'right' },
]

async function fetchMembers() {
  loading.value = true
  loadError.value = null
  try {
    members.value = await listOrganisationMembers()
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Unable to load organisation members.'
  } finally {
    loading.value = false
  }
}

function openRoleModal(member: ProfileRow) {
  editingMember.value = member
  selectedRole.value = member.role
  selectedCanApprove.value = member.can_final_approve
  modalError.value = null
}

function closeRoleModal() {
  editingMember.value = null
  modalError.value = null
}

async function handleRoleSave() {
  if (!editingMember.value) return
  savingRole.value = true
  modalError.value = null

  try {
    const updated = await updateMemberGovernanceRole({
      targetUserId: editingMember.value.id,
      newRole: selectedRole.value,
      canFinalApprove: selectedRole.value === 'governance_reviewer' ? selectedCanApprove.value : false,
    })

    members.value = members.value.map((m) => (m.id === updated.id ? updated : m))
    if (currentProfile.value?.id === updated.id) {
      await refreshProfile()
    }

    toast.success(
      'Governance role updated',
      `${updated.full_name} is now ${formatRole(updated.role)}.`,
    )
    closeRoleModal()
  } catch (err) {
    modalError.value = err instanceof Error ? err.message : 'Failed to update governance role.'
  } finally {
    savingRole.value = false
  }
}

onMounted(() => {
  void fetchMembers()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h2 class="text-xl font-semibold text-slate-900">Team &amp; Governance Roles</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          Assign Governance Reviewer privileges and optional final-approval authority. Every role
          change is enforced server-side via PostgreSQL and logged in the immutable audit ledger.
        </p>
      </div>
      <AppButton variant="secondary" size="sm" :loading="loading" @click="fetchMembers">
        <RefreshCw class="h-3.5 w-3.5" aria-hidden="true" />
        Refresh
      </AppButton>
    </div>

    <AlertBanner v-if="loadError" variant="error" title="Unable to load members">
      {{ loadError }}
    </AlertBanner>

    <DataTable
      :columns="columns"
      :rows="members"
      :loading="loading"
      empty-title="No organisation members found"
      empty-description="Registered accounts associated with this organisation will appear here."
    >
      <template #cell-full_name="{ row }">
        <p class="font-medium text-slate-900">
          {{ row.full_name }}
          <span
            v-if="row.id === currentProfile?.id"
            class="ml-1.5 rounded bg-slate-100 px-1.5 py-0.5 text-[11px] font-medium text-slate-600"
          >
            You
          </span>
        </p>
        <p class="text-xs text-slate-500">{{ row.email }}</p>
      </template>

      <template #cell-affiliation="{ row }">
        <span>{{ row.affiliation || '—' }}</span>
      </template>

      <template #cell-role="{ row }">
        <StatusBadge
          :status="row.role"
          :label="formatRole(row.role)"
          :tone="row.role === 'org_admin' ? 'success' : row.role === 'governance_reviewer' ? 'info' : 'neutral'"
        />
      </template>

      <template #cell-can_final_approve="{ row }">
        <span
          v-if="row.role === 'org_admin'"
          class="text-xs font-medium text-emerald-700"
        >
          Full Admin Authority
        </span>
        <span
          v-else-if="row.role === 'governance_reviewer' && row.can_final_approve"
          class="text-xs font-medium text-brand-700"
        >
          Recommend &amp; Final Approve
        </span>
        <span
          v-else-if="row.role === 'governance_reviewer'"
          class="text-xs text-slate-600"
        >
          Recommend Only
        </span>
        <span v-else class="text-xs text-slate-400">N/A</span>
      </template>

      <template #cell-account_status="{ row }">
        <StatusBadge :status="row.account_status" />
      </template>

      <template #cell-created_at="{ row }">
        <span class="text-xs text-slate-600">{{ formatDate(row.created_at) }}</span>
      </template>

      <template #cell-actions="{ row }">
        <AppButton variant="secondary" size="sm" @click="openRoleModal(row)">
          <UserCog class="h-3.5 w-3.5" aria-hidden="true" />
          Manage Role
        </AppButton>
      </template>
    </DataTable>

    <ConfirmModal
      :open="Boolean(editingMember)"
      title="Update Governance Role"
      :description="editingMember ? `Modify permissions for ${editingMember.full_name} (${editingMember.email}).` : undefined"
      confirm-label="Save Role"
      :loading="savingRole"
      @close="closeRoleModal"
      @confirm="handleRoleSave"
    >
      <div class="space-y-4">
        <AlertBanner v-if="modalError" variant="error">
          {{ modalError }}
        </AlertBanner>

        <div>
          <label for="member-role-select" class="block text-sm font-medium text-slate-700">
            Role
          </label>
          <select
            id="member-role-select"
            v-model="selectedRole"
            class="mt-1.5 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-brand-700"
          >
            <option value="researcher">Researcher</option>
            <option value="governance_reviewer">Governance Reviewer</option>
            <option value="org_admin">Organisation Admin</option>
          </select>
        </div>

        <div
          v-if="selectedRole === 'governance_reviewer'"
          class="rounded-md border border-slate-200 bg-slate-50 p-3.5"
        >
          <label class="flex items-start gap-2.5 cursor-pointer">
            <input
              v-model="selectedCanApprove"
              type="checkbox"
              class="mt-0.5 h-4 w-4 rounded border-slate-300 text-brand-700 focus:ring-brand-700"
            />
            <span class="text-xs text-slate-700">
              <strong class="block font-semibold text-slate-900">
                Grant final approval &amp; revocation authority
              </strong>
              When enabled, this reviewer may directly approve, reject, or revoke requests (subject
              to CPBAC policy checks). When disabled, they may submit recommendations only.
            </span>
          </label>
        </div>

        <div class="flex items-start gap-2 text-xs text-slate-500">
          <Shield class="h-4 w-4 text-brand-700 shrink-0 mt-0.5" aria-hidden="true" />
          <span>
            PostgreSQL blocks removing the last active Organisation Administrator and records this
            change in the immutable audit log.
          </span>
        </div>
      </div>
    </ConfirmModal>
  </div>
</template>

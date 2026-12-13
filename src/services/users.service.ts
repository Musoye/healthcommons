import { requireSupabase } from '@/lib/supabase'
import type { ProfileRow } from '@/types/database'
import type { UserRole } from '@/types/ui'

export async function listOrganisationMembers(): Promise<ProfileRow[]> {
  const client = requireSupabase()
  const { data, error } = await client
    .from('profiles')
    .select('*')
    .order('role', { ascending: true })
    .order('full_name', { ascending: true })

  if (error) {
    throw new Error(error.message)
  }

  return (data ?? []) as ProfileRow[]
}

export async function updateMemberGovernanceRole(params: {
  targetUserId: string
  newRole: UserRole
  canFinalApprove: boolean
}): Promise<ProfileRow> {
  const client = requireSupabase()
  const { data, error } = await client.rpc('update_member_governance_role', {
    p_target_user_id: params.targetUserId,
    p_new_role: params.newRole,
    p_can_final_approve: params.canFinalApprove,
  })

  if (error) {
    throw new Error(error.message)
  }

  return data as ProfileRow
}

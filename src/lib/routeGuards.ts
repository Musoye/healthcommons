import type { UserRole } from '@/types/ui'

export interface RouteAccessContext {
  isAuthenticated: boolean
  role: UserRole | null
  requiresAuth?: boolean
  publicOnly?: boolean
  allowedRoles?: UserRole[]
  targetFullPath: string
}

export interface RouteGuardDecision {
  allow: boolean
  redirectTo?: string
  reason?: string
}

export function getDefaultHomeRoute(role: UserRole | null): string {
  if (!role) return '/login'
  return role === 'researcher' ? '/researcher' : '/governance'
}

/**
 * Pure UX navigation guard logic.
 * NOTE: This is strictly a presentation-layer convenience; all real data access
 * and mutation permissions are independently enforced in PostgreSQL RLS & RPCs.
 */
export function evaluateRouteAccess(ctx: RouteAccessContext): RouteGuardDecision {
  if (ctx.publicOnly && ctx.isAuthenticated) {
    return {
      allow: false,
      redirectTo: getDefaultHomeRoute(ctx.role),
    }
  }

  if (ctx.requiresAuth && !ctx.isAuthenticated) {
    const encoded = encodeURIComponent(ctx.targetFullPath)
    return {
      allow: false,
      redirectTo: `/login?redirect=${encoded}`,
    }
  }

  if (ctx.allowedRoles && ctx.allowedRoles.length > 0) {
    if (!ctx.role || !ctx.allowedRoles.includes(ctx.role)) {
      return {
        allow: false,
        redirectTo: getDefaultHomeRoute(ctx.role),
        reason: 'Your account role does not have access to that workspace view.',
      }
    }
  }

  return { allow: true }
}

import { describe, expect, it } from 'vitest'
import { evaluateRouteAccess, getDefaultHomeRoute } from '@/lib/routeGuards'

describe('routeGuards', () => {
  it('computes default home routes per role', () => {
    expect(getDefaultHomeRoute(null)).toBe('/login')
    expect(getDefaultHomeRoute('researcher')).toBe('/researcher')
    expect(getDefaultHomeRoute('governance_reviewer')).toBe('/governance')
    expect(getDefaultHomeRoute('org_admin')).toBe('/governance')
  })

  it('redirects unauthenticated users away from protected routes to login with redirect query', () => {
    const decision = evaluateRouteAccess({
      isAuthenticated: false,
      role: null,
      requiresAuth: true,
      targetFullPath: '/governance/datasets',
    })
    expect(decision.allow).toBe(false)
    expect(decision.redirectTo).toBe('/login?redirect=%2Fgovernance%2Fdatasets')
  })

  it('redirects authenticated users away from public-only login/register routes', () => {
    const res = evaluateRouteAccess({
      isAuthenticated: true,
      role: 'researcher',
      publicOnly: true,
      targetFullPath: '/login',
    })
    expect(res.allow).toBe(false)
    expect(res.redirectTo).toBe('/researcher')
  })

  it('enforces allowedRoles UX redirects per workspace', () => {
    const blockedResearcher = evaluateRouteAccess({
      isAuthenticated: true,
      role: 'researcher',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
      targetFullPath: '/governance/requests',
    })
    expect(blockedResearcher.allow).toBe(false)
    expect(blockedResearcher.redirectTo).toBe('/researcher')

    const blockedReviewerOnAdminOnly = evaluateRouteAccess({
      isAuthenticated: true,
      role: 'governance_reviewer',
      requiresAuth: true,
      allowedRoles: ['org_admin'],
      targetFullPath: '/governance/users',
    })
    expect(blockedReviewerOnAdminOnly.allow).toBe(false)
    expect(blockedReviewerOnAdminOnly.redirectTo).toBe('/governance')

    const allowedAdmin = evaluateRouteAccess({
      isAuthenticated: true,
      role: 'org_admin',
      requiresAuth: true,
      allowedRoles: ['org_admin'],
      targetFullPath: '/governance/users',
    })
    expect(allowedAdmin.allow).toBe(true)
  })
})

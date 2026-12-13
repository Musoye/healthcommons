import { createRouter, createWebHistory, type RouteRecordRaw } from 'vue-router'
import { useAuth } from '@/composables/useAuth'
import { useToast } from '@/composables/useToast'
import { evaluateRouteAccess, getDefaultHomeRoute } from '@/lib/routeGuards'
import type { UserRole } from '@/types/ui'

declare module 'vue-router' {
  interface RouteMeta {
    title?: string
    layout?: 'auth' | 'app'
    requiresAuth?: boolean
    publicOnly?: boolean
    allowedRoles?: UserRole[]
  }
}

const routes: RouteRecordRaw[] = [
  {
    path: '/',
    name: 'home',
    redirect: () => {
      const { isAuthenticated, role } = useAuth()
      return isAuthenticated.value ? getDefaultHomeRoute(role.value) : '/login'
    },
  },
  // Auth routes
  {
    path: '/login',
    name: 'login',
    component: () => import('@/views/auth/LoginView.vue'),
    meta: {
      title: 'Sign In',
      layout: 'auth',
      publicOnly: true,
    },
  },
  {
    path: '/register',
    name: 'register',
    component: () => import('@/views/auth/RegisterView.vue'),
    meta: {
      title: 'Register Researcher Account',
      layout: 'auth',
      publicOnly: true,
    },
  },
  // Shared authenticated route
  {
    path: '/profile',
    name: 'profile',
    component: () => import('@/views/shared/ProfileView.vue'),
    meta: {
      title: 'Account & Profile',
      requiresAuth: true,
    },
  },
  // Researcher Workspace
  {
    path: '/researcher',
    name: 'researcher-dashboard',
    component: () => import('@/views/researcher/ResearcherDashboardView.vue'),
    meta: {
      title: 'Researcher Dashboard',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  {
    path: '/datasets',
    name: 'dataset-catalogue',
    component: () => import('@/views/researcher/DatasetCatalogueView.vue'),
    meta: {
      title: 'Dataset Catalogue',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  {
    path: '/datasets/:id',
    name: 'dataset-detail',
    component: () => import('@/views/researcher/DatasetDetailView.vue'),
    meta: {
      title: 'Dataset Detail',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  {
    path: '/datasets/:id/request',
    name: 'submit-request',
    component: () => import('@/views/researcher/SubmitRequestView.vue'),
    meta: {
      title: 'Submit Research Access Request',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  {
    path: '/requests',
    name: 'my-requests',
    component: () => import('@/views/researcher/MyRequestsView.vue'),
    meta: {
      title: 'My Access Requests',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  {
    path: '/requests/:id',
    name: 'request-detail',
    component: () => import('@/views/researcher/RequestDetailView.vue'),
    meta: {
      title: 'Access Request Detail',
      requiresAuth: true,
      allowedRoles: ['researcher'],
    },
  },
  // Governance & Admin Workspace
  {
    path: '/governance',
    name: 'governance-dashboard',
    component: () => import('@/views/governance/GovernanceDashboardView.vue'),
    meta: {
      title: 'Governance Dashboard',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/datasets',
    name: 'manage-datasets',
    component: () => import('@/views/governance/ManageDatasetsView.vue'),
    meta: {
      title: 'Dataset Registry',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/consents',
    name: 'manage-consents',
    component: () => import('@/views/governance/ManageConsentsView.vue'),
    meta: {
      title: 'Consent Management',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/requests',
    name: 'review-queue',
    component: () => import('@/views/governance/ReviewQueueView.vue'),
    meta: {
      title: 'Review Queue',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/requests/:id',
    name: 'review-request-detail',
    component: () => import('@/views/governance/ReviewRequestDetailView.vue'),
    meta: {
      title: 'Governance Request Review',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/audit',
    name: 'audit-history',
    component: () => import('@/views/governance/AuditHistoryView.vue'),
    meta: {
      title: 'Audit History',
      requiresAuth: true,
      allowedRoles: ['org_admin', 'governance_reviewer'],
    },
  },
  {
    path: '/governance/users',
    name: 'manage-users',
    component: () => import('@/views/governance/ManageUsersView.vue'),
    meta: {
      title: 'Team & Roles',
      requiresAuth: true,
      allowedRoles: ['org_admin'],
    },
  },
  // Design System Verification Route
  {
    path: '/design-system',
    name: 'design-system',
    component: () => import('@/views/DesignSystemView.vue'),
    meta: {
      title: 'Design System',
    },
  },
  {
    path: '/:pathMatch(.*)*',
    name: 'not-found',
    component: () => import('@/views/NotFoundView.vue'),
    meta: {
      title: 'Page Not Found',
    },
  },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
})

router.beforeEach(async (to) => {
  const { initAuth, isAuthenticated, role } = useAuth()
  await initAuth()

  const decision = evaluateRouteAccess({
    isAuthenticated: isAuthenticated.value,
    role: role.value,
    requiresAuth: to.meta.requiresAuth,
    publicOnly: to.meta.publicOnly,
    allowedRoles: to.meta.allowedRoles,
    targetFullPath: to.fullPath,
  })

  if (!decision.allow && decision.redirectTo) {
    if (decision.reason) {
      useToast().warning('Workspace restricted', decision.reason)
    }
    return decision.redirectTo
  }

  return true
})

router.afterEach((to) => {
  const title = to.meta.title as string | undefined
  document.title = title ? `${title} · HealthCommons` : 'HealthCommons — Health Data Governance'
})

export default router

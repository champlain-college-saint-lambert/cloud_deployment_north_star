import { createRouter, createWebHistory } from "vue-router";
import { Permission } from "./auth/permissions";
import StatusPage from "./features/StatusPage.vue";
import type { AccessDecision, createSession } from "./auth/session";

declare module "vue-router" {
  interface RouteMeta {
    requiresAuth?: boolean;
    permission?: Permission;
  }
}

export function accessRedirect(decision: AccessDecision, destination: string) {
  if (decision === "signin")
    return { name: "signin", query: { return: destination } };
  if (decision === "forbidden") return { name: "forbidden" };
  return undefined;
}

export function demoRouter(session: ReturnType<typeof createSession>) {
  const router = createRouter({
    history: createWebHistory(),
    routes: [
      { path: "/", component: () => import("./features/HomePage.vue") },
      {
        path: "/public",
        component: () => import("./features/PublicPage.vue"),
      },
      {
        path: "/protected",
        component: () => import("./features/ProtectedPage.vue"),
        meta: { requiresAuth: true },
      },
      // UI guards complement backend authorization. See docs/adapting-identity-providers.md.
      {
        path: "/customer",
        component: () => import("./features/CustomerPage.vue"),
        meta: { requiresAuth: true, permission: Permission.READ_CUSTOMER },
      },
      {
        path: "/admin",
        component: () => import("./features/AdminPage.vue"),
        meta: {
          requiresAuth: true,
          permission: Permission.READ_ADMIN_MESSAGES,
        },
      },
      {
        path: "/profile",
        meta: { requiresAuth: true },
        component: () => import("./features/ProfilePage.vue"),
      },
      {
        path: "/playground",
        component: () => import("./features/PlaygroundPage.vue"),
      },
      {
        path: "/callback",
        component: () => import("./features/CallbackPage.vue"),
      },
      {
        path: "/signin",
        name: "signin",
        component: () => import("./features/SignInPage.vue"),
      },
      {
        path: "/forbidden",
        name: "forbidden",
        component: StatusPage,
        props: { title: "403 · Access denied" },
      },
      {
        path: "/:rest(.*)*",
        component: StatusPage,
        props: { title: "404 · Page not found" },
      },
    ],
  });
  router.beforeEach((to) => {
    if (!to.meta.requiresAuth) return;
    return accessRedirect(session.checkAccess(to.meta.permission), to.fullPath);
  });
  return router;
}

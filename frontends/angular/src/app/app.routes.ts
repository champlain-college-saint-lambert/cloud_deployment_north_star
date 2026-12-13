import type { Routes } from "@angular/router";
import { requireAccess } from "./core/auth/access-guard";
import { Permission } from "./core/auth/permissions";

export const routes: Routes = [
  {
    path: "",
    loadComponent: () =>
      import("./features/home/home").then((module) => module.HomePage),
  },
  {
    path: "public",
    loadComponent: () =>
      import("./features/public/public").then((module) => module.PublicPage),
  },
  {
    path: "protected",
    canActivate: [requireAccess()],
    loadComponent: () =>
      import("./features/protected/protected").then(
        (module) => module.ProtectedPage,
      ),
  },
  // UI guards complement backend authorization. See docs/adapting-identity-providers.md.
  {
    path: "customer",
    canActivate: [requireAccess(Permission.READ_CUSTOMER)],
    loadComponent: () =>
      import("./features/customer/customer").then(
        (module) => module.CustomerPage,
      ),
  },
  {
    path: "admin",
    canActivate: [requireAccess(Permission.READ_ADMIN_MESSAGES)],
    loadComponent: () =>
      import("./features/admin/admin").then((module) => module.AdminPage),
  },
  {
    path: "profile",
    canActivate: [requireAccess()],
    loadComponent: () =>
      import("./features/profile/profile").then((module) => module.ProfilePage),
  },
  {
    path: "playground",
    loadComponent: () =>
      import("./features/playground/playground").then(
        (module) => module.PlaygroundPage,
      ),
  },
  {
    path: "callback",
    loadComponent: () =>
      import("./features/callback/callback").then(
        (module) => module.CallbackPage,
      ),
  },
  {
    path: "signin",
    loadComponent: () =>
      import("./features/signin/signin").then((module) => module.SignInPage),
  },
  {
    path: "forbidden",
    data: { title: "403 · Access denied" },
    loadComponent: () =>
      import("./features/status/status").then((module) => module.StatusPage),
  },
  {
    path: "**",
    data: { title: "404 · Page not found" },
    loadComponent: () =>
      import("./features/status/status").then((module) => module.StatusPage),
  },
];

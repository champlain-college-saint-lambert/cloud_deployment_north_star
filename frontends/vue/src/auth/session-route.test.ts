// @vitest-environment happy-dom

import { User } from "oidc-client-ts";
import { expect, it, vi } from "vitest";
import { createApp, shallowReadonly, shallowRef } from "vue";
import App from "../App.vue";
import { demoRouter } from "../router";
import { Permission } from "./permissions";
import { sessionKey, type createSession } from "./session";
import { bearer, can } from "./token";

function userWith(permission: Permission) {
  const claims = btoa(JSON.stringify({ permissions: [permission] }));
  return new User({
    access_token: `header.${claims}.signature`,
    token_type: "Bearer",
    profile: {
      sub: "fixture",
      iss: "https://issuer.example/",
      aud: "spa",
      exp: 1,
      iat: 1,
    },
    expires_at: Math.floor(Date.now() / 1000) + 60,
  });
}

it("rechecks the open Vue route when the session event replaces the user's grants", async () => {
  const user = shallowRef<User | null>(userWith(Permission.READ_CUSTOMER));
  const session = {
    user: shallowReadonly(user),
    config: {
      issuer: "https://issuer.example/",
      clientId: "spa",
      audience: "api",
      scopes: "openid",
      publicUrl: "http://localhost:3000",
      callbackUrl: "http://localhost:3000/callback",
      logoutUrl: "http://localhost:3000/",
    },
    isAuthenticated: () => !!bearer(user.value),
    getAccessToken: () => bearer(user.value),
    hasPermission: (permission: Permission) => can(user.value, permission),
    checkAccess(permission?: Permission) {
      if (!bearer(user.value)) return "signin";
      return permission && !can(user.value, permission)
        ? "forbidden"
        : "allowed";
    },
    restore: vi.fn(),
    finish: vi.fn(),
    login: vi.fn(),
    logout: vi.fn(),
    dispose: vi.fn(),
  } satisfies ReturnType<typeof createSession>;
  const router = demoRouter(session);
  const target = document.createElement("div");
  const app = createApp(App, { restoreFailed: false });
  vi.stubGlobal(
    "fetch",
    vi.fn(async () => Response.json({ text: "fixture" })),
  );
  app.provide(sessionKey, session).use(router);
  try {
    await router.push("/customer");
    app.mount(target);
    expect(target.querySelector("h1")?.textContent).toBe("Customer");

    user.value = userWith(Permission.READ_ADMIN_MESSAGES);
    await vi.waitFor(() => {
      expect(router.currentRoute.value.path).toBe("/forbidden");
      expect(target.querySelector("h1")?.textContent).toContain(
        "Access denied",
      );
      expect(target.querySelector('a[href="/customer"]')).toBeNull();
      expect(target.querySelector('a[href="/admin"]')).not.toBeNull();
    });
  } finally {
    app.unmount();
    vi.unstubAllGlobals();
  }
});

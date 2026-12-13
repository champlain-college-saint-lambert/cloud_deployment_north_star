// @vitest-environment happy-dom

import { User } from "oidc-client-ts";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { MemoryRouter } from "react-router";
import { expect, it, vi } from "vitest";
import { Permission } from "./permissions";
import { RequireAccess } from "./RequireAccess";

const auth = vi.hoisted(() => ({
  isLoading: true,
  isAuthenticated: false,
  user: null as User | null,
}));
vi.mock("react-oidc-context", () => ({ useAuth: () => auth }));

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

it("waits for restoration and removes content when the SDK publishes a different grant", async () => {
  vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
  const target = document.createElement("div");
  const root = createRoot(target);
  const render = () =>
    act(async () =>
      root.render(
        <MemoryRouter initialEntries={["/customer"]}>
          <RequireAccess permission={Permission.READ_CUSTOMER}>
            Customer-only content
          </RequireAccess>
        </MemoryRouter>,
      ),
    );

  try {
    await render();
    expect(target.textContent).toBe("Restoring session…");

    auth.isLoading = false;
    auth.isAuthenticated = true;
    auth.user = userWith(Permission.READ_CUSTOMER);
    await render();
    expect(target.textContent).toBe("Customer-only content");

    auth.user = userWith(Permission.READ_ADMIN_MESSAGES);
    await render();
    expect(target.textContent).toContain("Access denied");
    expect(target.textContent).not.toContain("Customer-only content");

    auth.user = null;
    auth.isAuthenticated = false;
    await render();
    expect(target.textContent).toContain("Sign in required");
  } finally {
    await act(async () => root.unmount());
    vi.unstubAllGlobals();
  }
});

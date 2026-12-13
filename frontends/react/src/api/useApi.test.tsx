// @vitest-environment happy-dom

import { act } from "react";
import { createRoot } from "react-dom/client";
import { expect, it, vi } from "vitest";
import { endpoints } from "./endpoints";
import { useResponse } from "./useApi";

const state = vi.hoisted(() => ({
  user: {
    expired: false,
    access_token: "first",
    profile: { sub: "same-user" },
  },
}));
vi.mock("../auth/session", () => ({ useSession: () => state }));

function Customer() {
  const result = useResponse(endpoints.customer);
  return <output>{result ? JSON.stringify(result.body) : "Loading"}</output>;
}

it("clears a previous response when the same subject starts a different session", async () => {
  vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
  let finishRequest!: (response: Response) => void;
  vi.stubGlobal(
    "fetch",
    vi
      .fn()
      .mockResolvedValueOnce(Response.json({ text: "previous session" }))
      .mockImplementationOnce(
        () =>
          new Promise<Response>((resolve) => {
            finishRequest = resolve;
          }),
      ),
  );
  const target = document.createElement("div");
  const root = createRoot(target);

  try {
    await act(async () => root.render(<Customer />));
    expect(target.textContent).toContain("previous session");

    state.user = { ...state.user, access_token: "second" };
    await act(async () => root.render(<Customer />));
    expect(target.textContent).toBe("Loading");

    await act(async () =>
      finishRequest(Response.json({ text: "new session" })),
    );
    expect(target.textContent).toContain("new session");
  } finally {
    await act(async () => root.unmount());
    vi.unstubAllGlobals();
  }
});

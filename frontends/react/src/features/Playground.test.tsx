// @vitest-environment happy-dom
import { HttpMethod } from "../api/http-method";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { afterEach, expect, it, vi } from "vitest";
import { apiRequest } from "../api/client";
import { Playground } from "./Playground";

vi.mock("../auth/session", () => ({
  useSession: () => ({
    user: { expired: false, access_token: "fixture-token" },
    loading: false,
  }),
}));

afterEach(() => vi.unstubAllGlobals());

it("shows real response details inside the playground and lets the presenter omit the bearer", async () => {
  vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
  const fetchApi = vi.fn<typeof fetch>(
    async () => new Response('{"title":"Forbidden"}', { status: 403 }),
  );
  vi.stubGlobal("fetch", fetchApi);
  const target = document.createElement("div");
  document.body.appendChild(target);
  const root = createRoot(target);

  try {
    await act(async () => root.render(<Playground />));
    const protectedCard = [...target.querySelectorAll("article")].find(
      (card) => card.querySelector("h2")?.textContent === "Protected",
    )!;
    const button = protectedCard.querySelector("button")!;
    await act(async () => button.click());
    expect(protectedCard.textContent).toContain("HTTP 403");
    expect(protectedCard.textContent).not.toContain("fixture-token");
    expect(fetchApi.mock.calls[0][0]).toBe("/api/messages/protected");
    expect(
      new Headers(fetchApi.mock.calls[0][1]?.headers).get("Authorization"),
    ).toBe("Bearer fixture-token");

    await act(async () =>
      target.querySelector<HTMLInputElement>("input[type=checkbox]")!.click(),
    );
    fetchApi.mockImplementationOnce(
      async () => new Response('{"title":"Unauthorized"}', { status: 401 }),
    );
    await act(async () => button.click());
    expect(protectedCard.textContent).toContain("HTTP 401");
    expect(
      new Headers(fetchApi.mock.calls[1][1]?.headers).has("Authorization"),
    ).toBe(false);
    expect(fetchApi.mock.calls[1][1]?.redirect).toBe("error");
  } finally {
    await act(async () => root.unmount());
    target.remove();
  }
});

it("rejects an external API destination before fetching it", async () => {
  const fetchApi = vi.fn();
  vi.stubGlobal("fetch", fetchApi);
  await expect(
    apiRequest(
      { method: HttpMethod.GET, path: "/api/../private", auth: true },
      "fixture-token",
    ),
  ).rejects.toThrow("Untrusted");
  expect(fetchApi).not.toHaveBeenCalled();
});

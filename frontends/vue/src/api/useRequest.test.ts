// @vitest-environment happy-dom
import { HttpMethod } from "./http-method";
import { createApp, h, nextTick, ref } from "vue";
import { afterEach, expect, it, vi } from "vitest";
import { apiRequest } from "./client";
import { endpoints } from "./endpoints";
import { useExecute } from "./useRequest";
import { accessRedirect } from "../router";

vi.mock("../auth/session", async (importOriginal) => {
  const real = await importOriginal<typeof import("../auth/session")>();
  return {
    ...real,
    useSession: () => ({
      getAccessToken: () => "fixture-token",
    }),
  };
});
afterEach(() => vi.unstubAllGlobals());

it("executes on demand and retains server status when the token is omitted", async () => {
  const fetchApi = vi.fn<typeof fetch>(
    async () => new Response('{"title":"Unauthorized"}', { status: 401 }),
  );
  vi.stubGlobal("fetch", fetchApi);
  const omit = ref(false);
  const target = document.createElement("div");
  let action: ReturnType<typeof useExecute> | undefined;
  const app = createApp({
    setup() {
      action = useExecute(endpoints.protected, () => omit.value);
      return () => h("output", String(action?.result.value?.status ?? ""));
    },
  });
  app.mount(target);

  try {
    expect(fetchApi).not.toHaveBeenCalled();
    await action!.execute();
    expect(
      new Headers(fetchApi.mock.calls[0][1]?.headers).has("Authorization"),
    ).toBe(true);
    omit.value = true;
    await action!.execute();
    await nextTick();
    expect(target.textContent).toBe("401");
    expect(
      new Headers(fetchApi.mock.calls[1][1]?.headers).has("Authorization"),
    ).toBe(false);
    expect(action!.result.value).toMatchObject({
      status: 401,
      attached: false,
      body: { title: "Unauthorized" },
    });
  } finally {
    app.unmount();
  }
});

it("keeps external destinations outside the API client and distinguishes the guard outcomes", async () => {
  const fetchApi = vi.fn();
  vi.stubGlobal("fetch", fetchApi);
  await expect(
    apiRequest(
      { method: HttpMethod.GET, path: "/api/../private", auth: true },
      "fixture-token",
    ),
  ).rejects.toThrow("Untrusted");
  expect(fetchApi).not.toHaveBeenCalled();
  expect(accessRedirect("signin", "/customer")).toEqual({
    name: "signin",
    query: { return: "/customer" },
  });
  expect(accessRedirect("forbidden", "/customer")).toEqual({
    name: "forbidden",
  });
  expect(accessRedirect("allowed", "/customer")).toBeUndefined();
});

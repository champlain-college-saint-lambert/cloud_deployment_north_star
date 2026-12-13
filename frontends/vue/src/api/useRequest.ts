import { computed, onScopeDispose, shallowRef, watch } from "vue";
import { useSession } from "../auth/session";
import { apiRequest, type ApiResult } from "./client";
import type { Endpoint } from "./endpoints";

export function useMessage(
  endpoint: Pick<Endpoint, "auth" | "method" | "path">,
) {
  const { getAccessToken } = useSession();
  const token = computed(() => (endpoint.auth ? getAccessToken() : undefined));
  const result = shallowRef<ApiResult | null>(null);
  watch(
    token,
    (accessToken, _, onCleanup) => {
      const controller = new AbortController();
      onCleanup(() => controller.abort());
      result.value = null;
      void apiRequest(endpoint, accessToken, controller.signal)
        .then((response) => {
          if (!controller.signal.aborted) result.value = response;
        })
        .catch(() => {
          /* Navigation cancels the request. */
        });
    },
    { immediate: true },
  );
  return result;
}

export function useExecute(endpoint: Endpoint, omit: () => boolean) {
  const { getAccessToken } = useSession();
  const token = () => (endpoint.auth && !omit() ? getAccessToken() : undefined);
  const pending = shallowRef(false);
  const result = shallowRef<ApiResult | null>(null);
  let request: AbortController | undefined;
  onScopeDispose(() => request?.abort());

  async function execute() {
    if (pending.value) return;
    pending.value = true;
    const controller = new AbortController();
    request = controller;
    try {
      const response = await apiRequest(endpoint, token(), controller.signal);
      if (!controller.signal.aborted) result.value = response;
    } catch (error) {
      if (!controller.signal.aborted) throw error;
    } finally {
      request = undefined;
      if (!controller.signal.aborted) pending.value = false;
    }
  }

  return {
    result,
    pending,
    willAttach: computed(() => !!token()),
    execute,
  };
}

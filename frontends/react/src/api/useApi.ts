import { useEffect, useState } from "react";
import { useSession } from "../auth/session";
import { bearer } from "../auth/token";
import { apiRequest, type ApiResult } from "./client";
import type { Endpoint } from "./endpoints";

export function useResponse(endpoint: Endpoint) {
  const { user } = useSession();
  const session = endpoint.auth ? user : null;
  const [loaded, setLoaded] = useState<{
    endpoint: Endpoint;
    session: typeof session;
    result: ApiResult;
  } | null>(null);
  useEffect(() => {
    const controller = new AbortController();
    void apiRequest(endpoint, bearer(session), controller.signal)
      .then((result) => {
        if (!controller.signal.aborted)
          setLoaded({ endpoint, session, result });
      })
      .catch(() => {
        /* Effect cleanup cancels in-flight requests. */
      });
    return () => controller.abort();
  }, [endpoint, session]);
  return loaded && loaded.endpoint === endpoint && loaded.session === session
    ? loaded.result
    : null;
}

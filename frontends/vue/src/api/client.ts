import type { Endpoint } from "./endpoints";

export interface ApiResult {
  status: number | null;
  body: unknown;
  duration: number;
  attached: boolean;
}
interface BackendInfo {
  framework: string;
  provider: string;
}
function trustedApi(path: string, origin = location.origin): boolean {
  if (!path.startsWith("/api/")) return false;
  const url = new URL(path, origin);
  return (
    url.origin === origin &&
    url.pathname.startsWith("/api/") &&
    !/%|\\/.test(url.pathname)
  );
}
function decodeBody(text: string): unknown {
  try {
    return JSON.parse(text) as unknown;
  } catch {
    return text ? { detail: text.slice(0, 2500) } : null;
  }
}
export function describe(result: ApiResult): string {
  switch (result.status) {
    case null:
      return "Backend unavailable or request timed out.";
    case 200:
      return "The API accepted the request.";
    case 400:
      return "Check the request fields.";
    case 401:
      return "Authentication is missing, expired or invalid.";
    case 403:
      return "Access denied. The request lacks an application permission.";
    case 404:
      return "The API resource was not found.";
    case 502:
    case 503:
    case 504:
      return "An upstream service is unavailable.";
    default:
      return "The API returned an unexpected response.";
  }
}
export function backendInfo(result: ApiResult): BackendInfo | null {
  const data = result.body;
  if (
    result.status !== 200 ||
    typeof data !== "object" ||
    data === null ||
    !("framework" in data) ||
    typeof data.framework !== "string" ||
    !("provider" in data) ||
    typeof data.provider !== "string"
  )
    return null;
  return {
    framework: data.framework,
    provider: data.provider,
  };
}
export async function apiRequest(
  endpoint: Pick<Endpoint, "method" | "path" | "auth">,
  token?: string,
  signal?: AbortSignal,
): Promise<ApiResult> {
  if (!trustedApi(endpoint.path)) throw new Error("Untrusted API destination.");
  const authorization = endpoint.auth ? token : undefined;
  const headers = new Headers({
    Accept: "application/json, application/problem+json",
  });
  if (authorization) headers.set("Authorization", "Bearer " + authorization);
  const start = performance.now();
  try {
    const timeout = AbortSignal.timeout(10000);
    const response = await fetch(endpoint.path, {
      method: endpoint.method,
      headers,
      redirect: "error",
      credentials: "omit",
      signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
    });
    const content = await response.text();
    return {
      status: response.status,
      body: decodeBody(content),
      duration: Math.round(performance.now() - start),
      attached: !!authorization,
    };
  } catch (error) {
    if (signal?.aborted) throw error;
    return {
      status: null,
      body: null,
      duration: Math.round(performance.now() - start),
      attached: !!authorization,
    };
  }
}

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
export function trustedApi(path: string, origin = location.origin): boolean {
  if (!path.startsWith("/api/")) return false;
  const url = new URL(path, origin);
  return (
    url.origin === origin &&
    url.pathname.startsWith("/api/") &&
    !/%|\\/.test(url.pathname)
  );
}
export function decodeBody(text: string): unknown {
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

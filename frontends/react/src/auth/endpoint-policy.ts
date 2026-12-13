// The configured HTTPS issuer supplies endpoint URLs through its bound discovery document.
export function trustedEndpoint(value: string): URL {
  const url = new URL(value);
  if (url.protocol !== "https:" || url.username || url.password || url.hash)
    throw new Error("Invalid HTTPS identity provider endpoint.");
  return url;
}

export interface PublicConfig {
  issuer: string;
  clientId: string;
  audience: string;
  scopes: string;
  publicUrl: string;
  callbackUrl: string;
  logoutUrl: string;
}

export function requireAppOrigin(publicUrl: string, origin: string): void {
  if (publicUrl !== origin) {
    throw new Error(
      "The browser origin must match the configured APP_PUBLIC_URL.",
    );
  }
}

export function buildConfig(): PublicConfig {
  const publicUrl = import.meta.env.VITE_APP_PUBLIC_URL;
  requireAppOrigin(publicUrl, location.origin);
  return {
    issuer: import.meta.env.VITE_OIDC_ISSUER,
    clientId: import.meta.env.VITE_OIDC_CLIENT_ID,
    audience: import.meta.env.VITE_OIDC_AUDIENCE,
    scopes: import.meta.env.VITE_OIDC_SCOPES,
    publicUrl,
    callbackUrl: publicUrl + "/callback",
    logoutUrl: publicUrl + "/",
  };
}

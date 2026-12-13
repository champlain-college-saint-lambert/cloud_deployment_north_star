import { InjectionToken } from "@angular/core";
import { environment } from "../../environments/environment";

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
  const publicUrl = environment.APP_PUBLIC_URL;
  requireAppOrigin(publicUrl, location.origin);
  return {
    issuer: environment.OIDC_ISSUER,
    clientId: environment.OIDC_CLIENT_ID,
    audience: environment.OIDC_AUDIENCE,
    scopes: environment.OIDC_SCOPES,
    publicUrl,
    callbackUrl: publicUrl + "/callback",
    logoutUrl: publicUrl + "/",
  };
}

export const PUBLIC_CONFIG = new InjectionToken<PublicConfig>(
  "Public build configuration",
);

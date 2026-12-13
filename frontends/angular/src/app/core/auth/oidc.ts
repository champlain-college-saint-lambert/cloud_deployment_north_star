import {
  LogLevel,
  type OidcSecurityService,
  type OpenIdConfiguration,
} from "angular-auth-oidc-client";
import { firstValueFrom } from "rxjs";
import type { PublicConfig } from "../config";
import { trustedEndpoint } from "./endpoint-policy";

export function oidcSettings(config: PublicConfig): OpenIdConfiguration {
  return {
    configId: JSON.stringify([config.issuer, config.clientId]),
    authority: config.issuer,
    authWellknownEndpointUrl:
      config.issuer.replace(/\/$/, "") + "/.well-known/openid-configuration",
    clientId: config.clientId,
    redirectUrl: config.callbackUrl,
    postLogoutRedirectUri: config.logoutUrl,
    responseType: "code",
    scope: config.scopes,
    autoUserInfo: true,
    silentRenew: false,
    triggerRefreshWhenIdTokenExpired: false,
    logLevel: LogLevel.None,
    historyCleanupOff: true,
    triggerAuthorizationResultEvent: true,
    // See docs/adapting-identity-providers.md for other resource request parameters.
    customParamsAuthRequest: { audience: config.audience },
  };
}

export function returnPath(value: unknown): string {
  if (
    typeof value !== "string" ||
    !value.startsWith("/") ||
    value.startsWith("//")
  )
    return "/";
  const base = "https://local.invalid";
  const url = new URL(value, base);
  return url.origin === base && url.pathname !== "/callback"
    ? url.pathname + url.search + url.hash
    : "/";
}

export async function discover(
  oidc: OidcSecurityService,
  config: PublicConfig,
) {
  const metadata = await firstValueFrom(oidc.preloadAuthWellKnownDocument());
  if (metadata.issuer !== config.issuer)
    throw new Error("Unexpected discovery issuer.");
  for (const endpoint of [
    metadata.authorizationEndpoint,
    metadata.tokenEndpoint,
    metadata.jwksUri,
  ]) {
    if (!endpoint) throw new Error("Missing identity provider endpoint.");
    trustedEndpoint(endpoint);
  }
  for (const endpoint of [
    metadata.userInfoEndpoint,
    metadata.endSessionEndpoint,
  ]) {
    if (endpoint) trustedEndpoint(endpoint);
  }
  return metadata;
}

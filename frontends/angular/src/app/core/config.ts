import { InjectionToken } from "@angular/core";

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

function readSetting(record: Record<string, unknown>, key: string): string {
  const value = record[key];
  if (typeof value !== "string" || !value.trim()) {
    throw new Error(`Missing or invalid runtime setting: ${key}`);
  }
  return value;
}

export function parseConfig(
  raw: unknown,
  origin = location.origin,
): PublicConfig {
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
    throw new Error("Invalid runtime configuration payload.");
  }
  const record = raw as Record<string, unknown>;
  const publicUrl = readSetting(record, "APP_PUBLIC_URL");
  requireAppOrigin(publicUrl, origin);
  return {
    issuer: readSetting(record, "OIDC_ISSUER"),
    clientId: readSetting(record, "OIDC_CLIENT_ID"),
    audience: readSetting(record, "OIDC_AUDIENCE"),
    scopes: readSetting(record, "OIDC_SCOPES"),
    publicUrl,
    callbackUrl: publicUrl + "/callback",
    logoutUrl: publicUrl + "/",
  };
}

export async function loadConfig(): Promise<PublicConfig> {
  const response = await fetch("/config.json", { cache: "no-store" });
  if (!response.ok) {
    throw new Error(`Failed to load /config.json (${response.status}).`);
  }
  return parseConfig(await response.json());
}

export const PUBLIC_CONFIG = new InjectionToken<PublicConfig>(
  "Public runtime configuration",
);

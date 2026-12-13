import { Permission } from "./permissions";

export interface SessionUser {
  idToken?: string;
  accessToken: string;
  claims: Record<string, unknown>;
  expiresAt: number;
}

export function decodeSelected(
  token: string | undefined,
  part: "header" | "payload" = "payload",
): Record<string, unknown> {
  try {
    const segments = token?.split(".");
    if (segments?.length !== 3) return {};
    const bytes = Uint8Array.from(
      atob(
        segments[part === "header" ? 0 : 1]
          .replaceAll("-", "+")
          .replaceAll("_", "/"),
      ),
      (char) => char.charCodeAt(0),
    );
    return asClaims(JSON.parse(new TextDecoder().decode(bytes)));
  } catch {
    return {};
  }
}
function claimStrings(value: unknown): string[] {
  return Array.isArray(value) &&
    value.every((item): item is string => typeof item === "string")
    ? value
    : [];
}

// Decoded permissions guide the UI. The API validates the bearer token independently.
export function can(
  user: SessionUser | null | undefined,
  permission: Permission,
): boolean {
  return claimStrings(decodeSelected(bearer(user)).permissions).includes(
    permission,
  );
}
export function bearer(
  user: SessionUser | null | undefined,
): string | undefined {
  return user && user.expiresAt > Date.now() ? user.accessToken : undefined;
}
export function profile(user: SessionUser) {
  const id = decodeSelected(user.idToken);
  const access = decodeSelected(user.accessToken);
  const granted = claimStrings(access.permissions);
  const selected = (claims: Record<string, unknown>) =>
    Object.fromEntries(
      [
        "iss",
        "sub",
        "aud",
        "exp",
        "iat",
        "nonce",
        "azp",
        "uid",
        "scope",
        "permissions",
      ].flatMap<[string, string | number | string[]]>((key) => {
        const value = claims[key];
        if (typeof value === "string" || typeof value === "number")
          return [[key, value]];
        return Array.isArray(value) ? [[key, claimStrings(value)]] : [];
      }),
    );
  const picture = user.claims.picture;
  return {
    name: optionalString(user.claims["name"]),
    email: optionalString(user.claims["email"]),
    subject: optionalString(user.claims["sub"]),
    picture:
      typeof picture === "string" && picture.startsWith("https://")
        ? picture
        : undefined,
    verified:
      typeof user.claims["email_verified"] === "boolean"
        ? user.claims["email_verified"]
        : undefined,
    permissions:
      user.expiresAt > Date.now()
        ? Object.values(Permission).filter((permission) =>
            granted.includes(permission),
          )
        : [],
    id: selected(id),
    access: selected(access),
  };
}
export const tokenExplanation =
  "The ID token tells the SPA who signed in. The access token is sent to the API, where the server validates its signature, issuer, audience, lifetime and token purpose. Decoding reads claims without verifying them. The issuer identifies the authority, the audience identifies the intended recipient and exp is the expiry in Unix seconds. Scopes describe delegated access. Roles group permissions, and the API enforces application permissions.";

function asClaims(value: unknown): Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

function optionalString(value: unknown) {
  return typeof value === "string" ? value : undefined;
}

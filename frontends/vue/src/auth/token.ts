import { decodeJwt } from "jose";
import type { User } from "oidc-client-ts";
import { Permission } from "./permissions";

function decodeSelected(token: string | undefined): Record<string, unknown> {
  try {
    return token ? decodeJwt(token) : {};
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
  user: User | null | undefined,
  permission: Permission,
): boolean {
  return claimStrings(decodeSelected(bearer(user)).permissions).includes(
    permission,
  );
}
export function bearer(user: User | null | undefined): string | undefined {
  return user?.expired === false ? user.access_token : undefined;
}
export function profile(user: User) {
  const id = decodeSelected(user.id_token);
  const access = decodeSelected(user.access_token);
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
  const picture = user.profile.picture;
  return {
    name: user.profile.name,
    email: user.profile.email,
    subject: user.profile.sub,
    picture:
      typeof picture === "string" && picture.startsWith("https://")
        ? picture
        : undefined,
    verified: user.profile.email_verified,
    permissions:
      user.expired === false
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

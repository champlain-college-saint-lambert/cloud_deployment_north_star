import { createRemoteJWKSet, jwtVerify } from "jose";
import {
  UserManager,
  type User,
  type UserManagerSettings,
} from "oidc-client-ts";
import type { PublicConfig } from "../config";
import { trustedEndpoint } from "./endpoint-policy";

export function oidcSettings(config: PublicConfig): UserManagerSettings {
  return {
    authority: config.issuer,
    fetchRequestCredentials: "omit",
    client_id: config.clientId,
    redirect_uri: config.callbackUrl,
    post_logout_redirect_uri: config.logoutUrl,
    response_type: "code",
    scope: config.scopes,
    loadUserInfo: true,
    requestTimeoutInSeconds: 10,
    filterProtocolClaims: false,
    monitorSession: false,
    automaticSilentRenew: false,
    // See docs/adapting-identity-providers.md for other resource request parameters.
    extraQueryParams: { audience: config.audience },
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
async function trustedMetadata(manager: UserManager, config: PublicConfig) {
  const metadata = await manager.metadataService.getMetadata();
  if (metadata?.issuer !== config.issuer)
    throw new Error("Unexpected discovery issuer.");
  for (const endpoint of [
    metadata.authorization_endpoint,
    metadata.token_endpoint,
    metadata.jwks_uri,
    metadata.userinfo_endpoint,
    metadata.end_session_endpoint,
  ]) {
    if (endpoint !== undefined) trustedEndpoint(endpoint);
  }
  return metadata;
}

function idTokenVerifier(manager: UserManager, config: PublicConfig) {
  let keys: ReturnType<typeof createRemoteJWKSet> | undefined;
  return async (user: User) => {
    const metadata = await trustedMetadata(manager, config);
    if (!user.id_token || !metadata.jwks_uri)
      throw new Error("Missing ID token or signing keys.");
    keys ??= createRemoteJWKSet(new URL(metadata.jwks_uri));
    const { payload } = await jwtVerify(user.id_token, keys, {
      issuer: config.issuer,
      audience: config.clientId,
      // oidc-client-ts does not verify the new ID token signature. Keep JOSE and the trusted algorithm.
      // See docs/adapting-identity-providers.md.
      algorithms: ["RS256"],
      requiredClaims: ["sub", "iat", "exp"],
    });
    if (
      !payload.sub?.trim() ||
      payload.sub !== user.profile.sub ||
      typeof payload.iat !== "number" ||
      !Number.isFinite(payload.iat) ||
      payload.iat > Date.now() / 1000 + 30 ||
      (payload.azp !== undefined && payload.azp !== config.clientId) ||
      (Array.isArray(payload.aud) &&
        payload.aud.some((audience) => audience !== config.clientId))
    ) {
      throw new Error("Unexpected ID token claims.");
    }
  };
}

// UserManager publishes UserLoaded after storeUser resolves.
export class VerifiedUserManager extends UserManager {
  private readonly verify: ReturnType<typeof idTokenVerifier>;

  constructor(private readonly config: PublicConfig) {
    super(oidcSettings(config));
    this.verify = idTokenVerifier(this, config);
  }

  override async signinRedirectCallback(url?: string): Promise<User> {
    await trustedMetadata(this, this.config);
    return super.signinRedirectCallback(url);
  }

  override async storeUser(user: User | null): Promise<void> {
    if (user) {
      if (user.expired !== false) throw new Error("Access token expired.");
      const current = await this._loadUser();
      // A refresh response may omit the ID token. The SDK carries forward the previous one.
      if (!user.id_token || user.id_token !== current?.id_token)
        await this.verify(user);
    }
    await super.storeUser(user);
  }
}

export async function beginSignIn(
  manager: UserManager,
  config: PublicConfig,
  path: string,
) {
  await trustedMetadata(manager, config);
  await manager.signinRedirect({
    state: returnPath(path),
    nonce: crypto.randomUUID(),
  });
}

export async function signOut(
  manager: UserManager,
  config: PublicConfig,
): Promise<void> {
  const user = await manager.getUser();
  await manager.removeUser();
  // Standard RP-initiated logout. See docs/adapting-identity-providers.md for hosted logout alternatives.
  if ((await trustedMetadata(manager, config)).end_session_endpoint) {
    await manager.signoutRedirect({ id_token_hint: user?.id_token });
  }
}

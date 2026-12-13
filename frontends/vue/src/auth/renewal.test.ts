// @vitest-environment happy-dom

import { exportJWK, generateKeyPair, SignJWT } from "jose";
import { User } from "oidc-client-ts";
import { expect, it, vi } from "vitest";
import type { PublicConfig } from "../config";
import { VerifiedUserManager } from "./oidc";

const config: PublicConfig = {
  issuer: "https://issuer.example/",
  clientId: "spa",
  audience: "spa",
  scopes: "openid profile",
  publicUrl: "http://localhost:3000",
  callbackUrl: "http://localhost:3000/callback",
  logoutUrl: "http://localhost:3000/",
};

it("renews with the previous ID token and rejects an invalid replacement", async () => {
  const manager = new VerifiedUserManager(config);
  const { privateKey, publicKey } = await generateKeyPair("RS256", {
    extractable: true,
  });
  const jwk = await exportJWK(publicKey);
  const start = Math.floor(Date.now() / 1000);
  const claims = {
    iss: config.issuer,
    aud: config.clientId,
    sub: "reader",
    iat: start,
    exp: start + 10,
  };
  const makeToken = (payload: typeof claims) =>
    new SignJWT(payload)
      .setProtectedHeader({ alg: "RS256", kid: "fixture" })
      .sign(privateKey);
  const idToken = await makeToken(claims);
  const wrongAudience = await makeToken({
    ...claims,
    aud: "another-client",
    iat: start + 30,
    exp: start + 300,
  });
  const tokenEndpoint = config.issuer + "token";
  const keysEndpoint = config.issuer + "jwks";
  const userInfoEndpoint = config.issuer + "userinfo";
  let replacement: string | undefined;
  const request = vi.fn(async (input: URL | string) => {
    switch (String(input)) {
      case config.issuer + ".well-known/openid-configuration":
        return Response.json({
          issuer: config.issuer,
          token_endpoint: tokenEndpoint,
          jwks_uri: keysEndpoint,
          userinfo_endpoint: userInfoEndpoint,
        });
      case keysEndpoint:
        return Response.json({ keys: [{ ...jwk, kid: "fixture" }] });
      case tokenEndpoint:
        return Response.json({
          access_token: "renewed-access",
          token_type: "Bearer",
          expires_in: 300,
          id_token: replacement,
        });
      case userInfoEndpoint:
        return Response.json({ sub: claims.sub });
      default:
        throw new Error("Unexpected fixture URL.");
    }
  });
  vi.stubGlobal("fetch", request);
  try {
    await manager.storeUser(
      new User({
        id_token: idToken,
        access_token: "initial-access",
        refresh_token: "fixture-refresh",
        token_type: "Bearer",
        scope: "openid profile",
        profile: claims,
        expires_at: start + 300,
      }),
    );
    vi.spyOn(Date, "now").mockReturnValue((start + 30) * 1000);
    request.mockClear();

    const renewed = await manager.signinSilent();
    expect(renewed?.access_token).toBe("renewed-access");
    expect(renewed?.id_token).toBe(idToken);
    expect(renewed?.expired).toBe(false);
    expect(request.mock.calls.map(([url]) => String(url))).not.toContain(
      keysEndpoint,
    );

    replacement = wrongAudience;
    await expect(manager.signinSilent()).rejects.toThrow(/aud/);
    expect((await manager.getUser())?.id_token).toBe(idToken);
  } finally {
    await manager.removeUser();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
  }
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { readPublicConfig } from "./build-config.mjs";

test("only publishes explicitly selected public settings", () => {
  const { env, origins } = readPublicConfig({
    OIDC_ISSUER: "https://issuer.example.test/pool",
    OIDC_ENDPOINT_ORIGINS:
      " https://keys.example.test  https://login.example.test ",
    CLIENT_SECRET: "excluded",
  });
  assert.deepEqual(origins, [
    "https://issuer.example.test",
    "https://keys.example.test",
    "https://login.example.test",
  ]);
  assert.equal(env.CLIENT_SECRET, undefined);
  assert.equal(env.OIDC_ENDPOINT_ORIGINS, undefined);
});

test("rejects unsafe issuer, origin and audience settings", () => {
  for (const input of [
    { OIDC_ISSUER: "http://issuer.example.test" },
    { OIDC_ISSUER: "https://issuer.example.test/pool\nadd_header" },
    { APP_PUBLIC_URL: "https://identity.example.invalid" },
    { OIDC_AUDIENCE: "   " },
    { OIDC_ENDPOINT_ORIGINS: "https://*.example.test" },
    { OIDC_ENDPOINT_ORIGINS: "http://keys.example.test" },
    { OIDC_ENDPOINT_ORIGINS: "https://keys.example.test/path" },
    { OIDC_ENDPOINT_ORIGINS: "https://user@keys.example.test" },
    { OIDC_SCOPES: "email" },
  ]) {
    assert.throws(
      () => readPublicConfig(input),
      /Invalid frontend build setting/,
    );
  }
});

test("allows the same public client ID and audience", () => {
  const { env } = readPublicConfig({
    OIDC_CLIENT_ID: "demo-spa",
    OIDC_AUDIENCE: "demo-spa",
  });
  assert.equal(env.OIDC_CLIENT_ID, env.OIDC_AUDIENCE);
});

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  readNginxConfig,
  readPublicConfig,
  renderNginxConfig,
} from "./build-config.mjs";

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

test("preserves default Docker Compose Nginx upstream config", () => {
  const template = readFileSync(
    new URL("./angular/nginx.conf", import.meta.url),
    "utf8",
  );
  const rendered = renderNginxConfig(
    template,
    "connect-src 'self' https://identity.example.invalid",
    readNginxConfig({}),
  );
  assert.match(rendered, /resolver 127\.0\.0\.11 valid=10s ipv6=off;/);
  assert.match(rendered, /server backend:8080 resolve;/);
  assert.match(rendered, /proxy_pass http:\/\/api_backend;/);
  assert.match(rendered, /proxy_set_header Host backend;/);
  assert.doesNotMatch(rendered, /proxy_ssl_verify/);
});

test("renders Azure Container Apps HTTPS internal upstream with TLS verification", () => {
  const template = readFileSync(
    new URL("./angular/nginx.conf", import.meta.url),
    "utf8",
  );
  const rendered = renderNginxConfig(
    template,
    "connect-src 'self' https://identity.example.invalid",
    readNginxConfig({
      API_UPSTREAM_SCHEME: "https",
      API_UPSTREAM_HOST:
        "ca-demo-prod-backend.internal.politepond-1234abcd.eastus2.azurecontainerapps.io",
      API_UPSTREAM_PORT: "443",
      NGINX_RESOLVER: "168.63.129.16",
    }),
  );
  assert.match(rendered, /resolver 168\.63\.129\.16 valid=10s ipv6=off;/);
  assert.match(
    rendered,
    /server ca-demo-prod-backend\.internal\.politepond-1234abcd\.eastus2\.azurecontainerapps\.io:443 resolve;/,
  );
  assert.match(rendered, /proxy_pass https:\/\/api_backend;/);
  assert.match(rendered, /proxy_ssl_server_name on;/);
  assert.match(rendered, /proxy_ssl_verify on;/);
  assert.match(
    rendered,
    /proxy_ssl_trusted_certificate \/etc\/ssl\/certs\/ca-certificates\.crt;/,
  );
});

test("rejects unsafe Nginx upstream settings", () => {
  for (const input of [
    { API_UPSTREAM_SCHEME: "ftp" },
    { API_UPSTREAM_HOST: "backend; add_header X-Bad 1" },
    { API_UPSTREAM_HOST: "bad..host" },
    { API_UPSTREAM_PORT: "0" },
    { API_UPSTREAM_PORT: "70000" },
    { API_UPSTREAM_PORT: "8080; return 200" },
    { NGINX_RESOLVER: "127.0.0.11\nserver_tokens on;" },
  ]) {
    assert.throws(
      () => readNginxConfig(input),
      /Invalid frontend build setting/,
    );
  }
});

test("renders runtime resolver placeholder and HTTP/1.1 directives across SPAs", () => {
  for (const app of ["angular", "vue", "react"]) {
    const template = readFileSync(
      new URL(`./${app}/nginx.conf`, import.meta.url),
      "utf8",
    );
    const rendered = renderNginxConfig(
      template,
      "connect-src 'self' https://identity.example.invalid",
      readNginxConfig({
        API_UPSTREAM_SCHEME: "https",
        API_UPSTREAM_HOST:
          "ca-demo-dev-backend.internal.kindsea-1234abcd.canadacentral.azurecontainerapps.io",
        API_UPSTREAM_PORT: "443",
        NGINX_RESOLVER: "auto",
      }),
    );
    assert.match(rendered, /resolver __RUNTIME_RESOLVER__ valid=10s ipv6=off;/);
    assert.match(rendered, /proxy_http_version 1\.1;/);
    assert.match(rendered, /proxy_set_header Connection "";/);
  }
});

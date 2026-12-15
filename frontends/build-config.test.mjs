import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import {
  readNginxConfig,
  readPublicConfig,
  renderNginxConfig,
} from "./build-config.mjs";

const entrypointPath = fileURLToPath(
  new URL("./docker-entrypoint.sh", import.meta.url),
);
const reactTemplatePath = fileURLToPath(
  new URL("./react/nginx.conf", import.meta.url),
);

function runEntrypoint(env, resolvContent = "nameserver 127.0.0.11\n") {
  const dir = mkdtempSync(join(tmpdir(), "entrypoint-test-"));
  const resolvPath = join(dir, "resolv.conf");
  writeFileSync(resolvPath, resolvContent);
  const childEnv = {
    PATH: process.env.PATH,
    RENDER_ONLY: "1",
    NGINX_TEMPLATE: reactTemplatePath,
    RUNTIME_CONFIG_DIR: dir,
    RESOLV_CONF: resolvPath,
    ...env,
  };
  try {
    const result = spawnSync("sh", [entrypointPath], {
      env: childEnv,
      encoding: "utf8",
    });
    const configJson =
      result.status === 0
        ? JSON.parse(readFileSync(join(dir, "config.json"), "utf8"))
        : null;
    const nginxConf =
      result.status === 0 ? readFileSync(join(dir, "nginx.conf"), "utf8") : "";
    return { ...result, configJson, nginxConf };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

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
    readNginxConfig({ NGINX_RESOLVER: "127.0.0.11" }),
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
      }),
    );
    assert.match(rendered, /resolver __RUNTIME_RESOLVER__ valid=10s ipv6=off;/);
    assert.match(rendered, /proxy_http_version 1\.1;/);
    assert.match(rendered, /proxy_set_header Connection "";/);
    assert.match(rendered, /location = \/config\.json \{/);
  }
});

test("entrypoint renders default Compose runtime config and excludes secrets", () => {
  const result = runEntrypoint({
    CLIENT_SECRET: "excluded",
    OIDC_ACCESS_TOKEN_CHECK: "aud=https://api.example.invalid",
  });
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.configJson, {
    APP_PUBLIC_URL: "http://localhost:3000",
    OIDC_ISSUER: "https://identity.example.invalid/",
    OIDC_CLIENT_ID: "demo-spa",
    OIDC_AUDIENCE: "https://api.example.invalid",
    OIDC_SCOPES: "openid profile email",
  });
  assert.match(result.nginxConf, /resolver 127\.0\.0\.11 valid=10s ipv6=off;/);
  assert.match(result.nginxConf, /server backend:8080 resolve;/);
  assert.match(result.nginxConf, /alias \/tmp\/config\.json;/);
});

test("entrypoint renders Azure Container Apps HTTPS runtime config and CoreDNS resolver", () => {
  const result = runEntrypoint(
    {
      APP_PUBLIC_URL: "https://ca-demo-dev-frontend.kindsea.canadacentral.azurecontainerapps.io",
      OIDC_ISSUER: "https://issuer.example.test/tenant/",
      OIDC_ENDPOINT_ORIGINS: " https://keys.example.test https://login.example.test ",
      OIDC_CLIENT_ID: "aca-spa",
      OIDC_AUDIENCE: "https://api.example.test",
      OIDC_SCOPES: "openid profile",
      API_UPSTREAM_SCHEME: "https",
      API_UPSTREAM_HOST:
        "ca-demo-dev-backend.internal.kindsea.canadacentral.azurecontainerapps.io",
      API_UPSTREAM_PORT: "443",
      NGINX_RESOLVER: "auto",
    },
    "search cluster.local\nnameserver 10.0.0.10\n",
  );
  assert.equal(result.status, 0, result.stderr);
  assert.equal(
    result.configJson.APP_PUBLIC_URL,
    "https://ca-demo-dev-frontend.kindsea.canadacentral.azurecontainerapps.io",
  );
  assert.match(result.nginxConf, /resolver 10\.0\.0\.10 valid=10s ipv6=off;/);
  assert.match(
    result.nginxConf,
    /connect-src 'self' https:\/\/issuer\.example\.test https:\/\/keys\.example\.test https:\/\/login\.example\.test;/,
  );
  assert.match(result.nginxConf, /proxy_http_version 1\.1;/);
  assert.match(result.nginxConf, /proxy_ssl_verify on;/);
  assert.match(result.nginxConf, /proxy_ssl_verify_depth 3;/);
});

test("entrypoint escapes quotes and backslashes cleanly in config.json", () => {
  const clientId = 'client\\"quoted\\id';
  const audience = 'https://api.example.test/a\\"b';
  const result = runEntrypoint({
    OIDC_CLIENT_ID: clientId,
    OIDC_AUDIENCE: audience,
  });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.configJson.OIDC_CLIENT_ID, clientId);
  assert.equal(result.configJson.OIDC_AUDIENCE, audience);
});

test("entrypoint rejects invalid runtime settings across all 10 variables", () => {
  const badCases = [
    ["APP_PUBLIC_URL", { APP_PUBLIC_URL: "http://example.org" }],
    ["APP_PUBLIC_URL", { APP_PUBLIC_URL: "https://example.org/" }],
    ["APP_PUBLIC_URL", { APP_PUBLIC_URL: "https://example.org:443" }],
    ["APP_PUBLIC_URL", { APP_PUBLIC_URL: "http://localhost:80" }],
    ["APP_PUBLIC_URL", { APP_PUBLIC_URL: "" }],
    ["OIDC_ISSUER", { OIDC_ISSUER: "http://issuer.example.test" }],
    ["OIDC_ISSUER", { OIDC_ISSUER: "https://issuer.example.test\nadd_header" }],
    [
      "OIDC_ENDPOINT_ORIGINS",
      {
        APP_PUBLIC_URL: "https://identity.example.invalid",
        OIDC_ISSUER: "https://identity.example.invalid/",
      },
    ],
    ["OIDC_ENDPOINT_ORIGINS", { OIDC_ENDPOINT_ORIGINS: "https://*.example.test" }],
    ["OIDC_ENDPOINT_ORIGINS", { OIDC_ENDPOINT_ORIGINS: "https://keys.example.test/path" }],
    ["OIDC_CLIENT_ID", { OIDC_CLIENT_ID: "   " }],
    ["OIDC_AUDIENCE", { OIDC_AUDIENCE: "api\nbad" }],
    ["OIDC_SCOPES", { OIDC_SCOPES: "email profile" }],
    ["API_UPSTREAM_SCHEME", { API_UPSTREAM_SCHEME: "ftp" }],
    ["API_UPSTREAM_HOST", { API_UPSTREAM_HOST: "backend; add_header X-Bad 1" }],
    ["API_UPSTREAM_HOST", { API_UPSTREAM_HOST: "bad..host" }],
    ["API_UPSTREAM_PORT", { API_UPSTREAM_PORT: "0" }],
    ["API_UPSTREAM_PORT", { API_UPSTREAM_PORT: "70000" }],
    ["NGINX_RESOLVER", { NGINX_RESOLVER: "127.0.0.11\nserver_tokens on;" }],
  ];
  for (const [variable, env] of badCases) {
    const result = runEntrypoint(env);
    assert.notEqual(result.status, 0, `Expected failure for ${variable}`);
    assert.match(
      result.stderr,
      new RegExp(`Invalid frontend runtime setting: ${variable}`),
    );
  }
});

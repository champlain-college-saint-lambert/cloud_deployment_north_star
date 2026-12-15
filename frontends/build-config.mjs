import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { parseEnv } from "node:util";
import { fileURLToPath } from "node:url";

const defaults = {
  APP_PUBLIC_URL: "http://localhost:3000",
  OIDC_ISSUER: "https://identity.example.invalid/",
  OIDC_CLIENT_ID: "demo-spa",
  OIDC_AUDIENCE: "https://api.example.invalid",
  OIDC_SCOPES: "openid profile email",
};

const nginxDefaults = {
  API_UPSTREAM_SCHEME: "http",
  API_UPSTREAM_HOST: "backend",
  API_UPSTREAM_PORT: "8080",
  NGINX_RESOLVER: "127.0.0.11",
};

function check(condition, variable) {
  if (!condition)
    throw new Error(`Invalid frontend build setting: ${variable}`);
}

function httpsUrl(value, variable) {
  const url = URL.canParse(value) ? new URL(value) : null;
  check(
    url?.protocol === "https:" &&
      !url.username &&
      !url.password &&
      !url.hash &&
      !/[\s\\]/.test(value) &&
      /^https:\/\/[a-z0-9.-]+(?::[0-9]+)?$/.test(url.origin),
    variable,
  );
  return url;
}

export function readNginxConfig(input) {
  const cfg = Object.fromEntries(
    Object.entries(nginxDefaults).map(([name, fallback]) => [
      name,
      (input[name] ?? "").trim() || fallback,
    ]),
  );
  check(
    cfg.API_UPSTREAM_SCHEME === "http" || cfg.API_UPSTREAM_SCHEME === "https",
    "API_UPSTREAM_SCHEME",
  );
  check(
    /^[a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?$/.test(cfg.API_UPSTREAM_HOST) &&
      !cfg.API_UPSTREAM_HOST.includes(".."),
    "API_UPSTREAM_HOST",
  );
  check(/^[0-9]{1,5}$/.test(cfg.API_UPSTREAM_PORT), "API_UPSTREAM_PORT");
  const port = Number(cfg.API_UPSTREAM_PORT);
  check(port >= 1 && port <= 65535, "API_UPSTREAM_PORT");
  check(
    /^[a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?$/.test(cfg.NGINX_RESOLVER) &&
      !cfg.NGINX_RESOLVER.includes(".."),
    "NGINX_RESOLVER",
  );
  return cfg;
}

export function renderNginxConfig(template, connect, nginxCfg) {
  const resolver =
    nginxCfg.NGINX_RESOLVER === "auto"
      ? "__RUNTIME_RESOLVER__"
      : nginxCfg.NGINX_RESOLVER;
  const tlsDirectives =
    nginxCfg.API_UPSTREAM_SCHEME === "https"
      ? [
          "",
          "            proxy_ssl_server_name on;",
          `            proxy_ssl_name ${nginxCfg.API_UPSTREAM_HOST};`,
          "            proxy_ssl_verify on;",
          "            proxy_ssl_verify_depth 3;",
          "            proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;",
        ].join("\n")
      : "";
  return template
    .replace("__OIDC_CONNECT_SRC__", connect)
    .replace("__NGINX_RESOLVER__", resolver)
    .replace(
      "__API_UPSTREAM_SERVER__",
      `${nginxCfg.API_UPSTREAM_HOST}:${nginxCfg.API_UPSTREAM_PORT}`,
    )
    .replace("__API_UPSTREAM_SCHEME__", nginxCfg.API_UPSTREAM_SCHEME)
    .replace("__API_UPSTREAM_HOST__", nginxCfg.API_UPSTREAM_HOST)
    .replace("__API_UPSTREAM_TLS__", tlsDirectives);
}

export function readPublicConfig(input) {
  const env = Object.fromEntries(
    Object.entries(defaults).map(([name, fallback]) => [
      name,
      input[name] ?? fallback,
    ]),
  );
  const issuer = httpsUrl(env.OIDC_ISSUER, "OIDC_ISSUER");
  check(!issuer.search && !env.OIDC_ISSUER.includes("#"), "OIDC_ISSUER");
  const app = URL.canParse(env.APP_PUBLIC_URL)
    ? new URL(env.APP_PUBLIC_URL)
    : null;
  check(
    app?.origin === env.APP_PUBLIC_URL &&
      (app.protocol === "https:" ||
        (app.protocol === "http:" &&
          ["localhost", "127.0.0.1"].includes(app.hostname))),
    "APP_PUBLIC_URL",
  );
  // Keep browser connection origins in build settings, independent of discovery metadata.
  const extra = (input.OIDC_ENDPOINT_ORIGINS ?? "")
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  for (const value of extra)
    check(
      httpsUrl(value, "OIDC_ENDPOINT_ORIGINS").origin === value,
      "OIDC_ENDPOINT_ORIGINS",
    );
  const origins = [...new Set([issuer.origin, ...extra])];
  check(!origins.includes(app.origin), "OIDC_ENDPOINT_ORIGINS");
  check(env.OIDC_CLIENT_ID.trim(), "OIDC_CLIENT_ID");
  check(env.OIDC_AUDIENCE.trim(), "OIDC_AUDIENCE");
  check(env.OIDC_SCOPES.split(/\s+/).includes("openid"), "OIDC_SCOPES");
  return { env, origins };
}

function prepare(framework, command) {
  const path = new URL("../.env", import.meta.url);
  const file = existsSync(path) ? parseEnv(readFileSync(path, "utf8")) : {};
  const merged = { ...file, ...process.env };
  const { env, origins } = readPublicConfig(merged);
  const nginxCfg = readNginxConfig(merged);
  const connect = `connect-src 'self' ${origins.join(" ")}`;
  if (command === "build") {
    mkdirSync(".build", { recursive: true });
    writeFileSync(
      ".build/nginx.conf",
      renderNginxConfig(readFileSync("nginx.conf", "utf8"), connect, nginxCfg),
    );
  }
  if (framework === "angular") {
    mkdirSync("src/environments", { recursive: true });
    writeFileSync(
      "src/environments/environment.ts",
      `export const environment = ${JSON.stringify(env, null, 2)};\n`,
    );
    return;
  }
  const args = command === "dev" ? ["--port", "3000"] : ["build"];
  const cleanEnv = Object.fromEntries(
    Object.entries(process.env).filter(([key]) => !key.startsWith("VITE_")),
  );
  for (const [key, value] of Object.entries(env))
    cleanEnv[`VITE_${key}`] = value;
  const result = spawnSync(
    process.execPath,
    ["node_modules/vite/bin/vite.js", ...args],
    {
      env: { ...cleanEnv, OIDC_DEV_CSP: connect },
      stdio: "inherit",
    },
  );
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  try {
    prepare(process.argv[2], process.argv[3]);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}

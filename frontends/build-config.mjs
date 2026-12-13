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
  const { env, origins } = readPublicConfig({ ...file, ...process.env });
  const connect = `connect-src 'self' ${origins.join(" ")}`;
  if (command === "build") {
    mkdirSync(".build", { recursive: true });
    writeFileSync(
      ".build/nginx.conf",
      readFileSync("nginx.conf", "utf8").replace(
        "__OIDC_CONNECT_SRC__",
        connect,
      ),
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

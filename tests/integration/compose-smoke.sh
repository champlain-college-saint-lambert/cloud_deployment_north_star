#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

export FRONTEND=${1:-angular}
export BACKEND=${2:-spring-boot}
case "$FRONTEND" in angular|vue|react) ;; *) exit 2 ;; esac
case "$BACKEND" in spring-boot|aspnet-core) ;; *) exit 2 ;; esac
compose=(docker compose --env-file .env.example --project-name "oidc-smoke-$FRONTEND-$BACKEND")

"${compose[@]}" config --format json | jq -e --arg frontend "$FRONTEND" --arg backend "$BACKEND" '
  (.services | keys) == ["backend", "frontend"] and
  .services.frontend.build.dockerfile == ("frontends/" + $frontend + "/Dockerfile") and
  (.services.backend.build.context | endswith("/backends/" + $backend)) and
  (.services.frontend.build.args // {} | length) == 0 and
  (.services.frontend.environment | keys) == ["APP_PUBLIC_URL", "OIDC_AUDIENCE", "OIDC_CLIENT_ID", "OIDC_ENDPOINT_ORIGINS", "OIDC_ISSUER", "OIDC_SCOPES"] and
  (.services.backend.environment | keys) == ["OIDC_ACCESS_TOKEN_CHECK", "OIDC_AUDIENCE", "OIDC_CLIENT_ID", "OIDC_ISSUER"] and
  (.services.backend.ports // [] | length) == 0' >/dev/null

if [[ ${3:-} != --config-only ]]; then
  trap '"${compose[@]}" down' EXIT
  "${compose[@]}" up -d --build --wait
  curl -fsS http://localhost:3000/customer | grep -q '<title>OIDC Reference</title>'
  curl -fsS http://localhost:3000/api/health | jq -e '.status == "up"'
  curl -fsS http://localhost:3000/api/messages/public | jq -e '.text == "This is a public message."'
  [[ $(curl -sS http://localhost:3000/api/messages/protected -o /dev/null -w '%{http_code}') == 401 ]]
  curl -fsS http://localhost:3000/config.json | jq -e '(keys | sort) == ["APP_PUBLIC_URL", "OIDC_AUDIENCE", "OIDC_CLIENT_ID", "OIDC_ISSUER", "OIDC_SCOPES"] and .APP_PUBLIC_URL == "http://localhost:3000" and .OIDC_ISSUER == "https://identity.example.invalid/"' >/dev/null
  curl -fsSI http://localhost:3000/config.json | grep -qi 'cache-control:.*no-store'
  [[ $(curl -sS http://localhost:3000/missing.json -o /dev/null -w '%{http_code}') == 404 ]]
  curl -fsSI http://localhost:3000/ | grep -qi 'content-security-policy:.*https://identity.example.invalid'
fi
printf 'PASS %s / %s\n' "$FRONTEND" "$BACKEND"

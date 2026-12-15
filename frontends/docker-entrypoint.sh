#!/bin/sh
set -eu

NGINX_TEMPLATE="${NGINX_TEMPLATE:-/etc/nginx/nginx.conf.template}"
OUT_DIR="${RUNTIME_CONFIG_DIR:-/tmp}"
RESOLV_CONF="${RESOLV_CONF:-/etc/resolv.conf}"

if [ ! -r "$NGINX_TEMPLATE" ]; then
  printf 'Missing readable Nginx template: %s\n' "$NGINX_TEMPLATE" >&2
  exit 1
fi

export NGINX_TEMPLATE OUT_DIR RESOLV_CONF

LC_ALL=C awk '
function fail(name) {
  printf "Invalid frontend runtime setting: %s\n", name > "/dev/stderr"
  exit 1
}

function trim(s) {
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  return s
}

function has_bad_url_chars(s) {
  return (s ~ /[[:cntrl:][:space:]\\@?#;"'\'']/)
}

function valid_host(h) {
  if (length(h) < 1 || length(h) > 253) return 0
  if (index(h, "..") > 0) return 0
  return (h ~ /^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$/)
}

function valid_port(p, allow_port_num_only) {
  if (p !~ /^[1-9][0-9]*$/ || length(p) > 5) return 0
  if ((p + 0) < 1 || (p + 0) > 65535) return 0
  return 1
}

# Validate an exact origin URL and return it, or "" on failure.
# When https_only is true, only https://<host>[:<port!=443>] is allowed.
# Otherwise http://(localhost|127.0.0.1)[:<port!=80>] is also allowed.
function check_exact_origin(url, https_only,    rest, scheme, host, port, cpos) {
  if (has_bad_url_chars(url)) return ""
  if (substr(url, 1, 8) == "https://") {
    scheme = "https"
    rest = substr(url, 9)
  } else if (!https_only && substr(url, 1, 7) == "http://") {
    scheme = "http"
    rest = substr(url, 8)
  } else {
    return ""
  }
  if (rest == "" || index(rest, "/") > 0) return ""
  cpos = index(rest, ":")
  if (cpos > 0) {
    host = substr(rest, 1, cpos - 1)
    port = substr(rest, cpos + 1)
    if (!valid_port(port)) return ""
    if (scheme == "https" && (port + 0) == 443) return ""
    if (scheme == "http" && (port + 0) == 80) return ""
  } else {
    host = rest
  }
  if (scheme == "http") {
    if (host != "localhost" && host != "127.0.0.1") return ""
  } else {
    if (!valid_host(host)) return ""
  }
  return url
}

# Validate OIDC_ISSUER and return its normalized origin (stripping :443), or "" on failure.
function check_issuer_and_origin(url,    rest, slash_pos, authority, host, port, cpos) {
  if (has_bad_url_chars(url)) return ""
  if (substr(url, 1, 8) != "https://") return ""
  rest = substr(url, 9)
  slash_pos = index(rest, "/")
  authority = (slash_pos > 0) ? substr(rest, 1, slash_pos - 1) : rest
  if (authority == "") return ""
  cpos = index(authority, ":")
  if (cpos > 0) {
    host = substr(authority, 1, cpos - 1)
    port = substr(authority, cpos + 1)
    if (!valid_port(port)) return ""
    if (!valid_host(host)) return ""
    if ((port + 0) == 443) return "https://" host
    return "https://" host ":" port
  }
  if (!valid_host(authority)) return ""
  return "https://" authority
}

function json_escape(s,    out, i, c) {
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else out = out c
  }
  return out
}

function replace_all(str, needle, repl,    out, idx, nlen) {
  out = ""
  nlen = length(needle)
  while ((idx = index(str, needle)) > 0) {
    out = out substr(str, 1, idx - 1) repl
    str = substr(str, idx + nlen)
  }
  return out str
}

function resolve_nameservers(resolv_path,    line, n, fields, v4, v6, ip) {
  v4 = ""
  v6 = ""
  while ((getline line < resolv_path) > 0) {
    n = split(line, fields, /[[:space:]]+/)
    if (n >= 2 && fields[1] == "nameserver") {
      ip = fields[2]
      if (ip ~ /^[0-9.]+$/ && index(ip, ":") == 0) {
        v4 = (v4 == "" ? ip : v4 " " ip)
      } else if (ip ~ /^[0-9a-fA-F:]+(%[a-zA-Z0-9._-]+)?$/) {
        sub(/%.*/, "", ip)
        if (index(ip, ":") > 0) ip = "[" ip "]"
        v6 = (v6 == "" ? ip : v6 " " ip)
      }
    }
  }
  close(resolv_path)
  if (v4 != "") return v4
  if (v6 != "") return v6
  return "127.0.0.11"
}

BEGIN {
  app_public_url = ("APP_PUBLIC_URL" in ENVIRON) ? ENVIRON["APP_PUBLIC_URL"] : "http://localhost:3000"
  oidc_issuer = ("OIDC_ISSUER" in ENVIRON) ? ENVIRON["OIDC_ISSUER"] : "https://identity.example.invalid/"
  oidc_endpoint_origins = ("OIDC_ENDPOINT_ORIGINS" in ENVIRON) ? ENVIRON["OIDC_ENDPOINT_ORIGINS"] : ""
  oidc_client_id = ("OIDC_CLIENT_ID" in ENVIRON) ? ENVIRON["OIDC_CLIENT_ID"] : "demo-spa"
  oidc_audience = ("OIDC_AUDIENCE" in ENVIRON) ? ENVIRON["OIDC_AUDIENCE"] : "https://api.example.invalid"
  oidc_scopes = ("OIDC_SCOPES" in ENVIRON) ? ENVIRON["OIDC_SCOPES"] : "openid profile email"

  api_scheme = trim(("API_UPSTREAM_SCHEME" in ENVIRON) ? ENVIRON["API_UPSTREAM_SCHEME"] : "")
  if (api_scheme == "") api_scheme = "http"
  api_host = trim(("API_UPSTREAM_HOST" in ENVIRON) ? ENVIRON["API_UPSTREAM_HOST"] : "")
  if (api_host == "") api_host = "backend"
  api_port = trim(("API_UPSTREAM_PORT" in ENVIRON) ? ENVIRON["API_UPSTREAM_PORT"] : "")
  if (api_port == "") api_port = "8080"
  nginx_resolver = trim(("NGINX_RESOLVER" in ENVIRON) ? ENVIRON["NGINX_RESOLVER"] : "")
  if (nginx_resolver == "") nginx_resolver = "auto"

  if (check_exact_origin(app_public_url, 0) == "") fail("APP_PUBLIC_URL")
  issuer_origin = check_issuer_and_origin(oidc_issuer)
  if (issuer_origin == "") fail("OIDC_ISSUER")

  if (oidc_endpoint_origins ~ /[[:cntrl:]]/) fail("OIDC_ENDPOINT_ORIGINS")
  origins[1] = issuer_origin
  origin_seen[issuer_origin] = 1
  origin_count = 1
  extra_trimmed = trim(oidc_endpoint_origins)
  if (extra_trimmed != "") {
    extra_n = split(extra_trimmed, extra_arr, /[[:space:]]+/)
    for (i = 1; i <= extra_n; i++) {
      if (extra_arr[i] == "") continue
      if (check_exact_origin(extra_arr[i], 1) == "") fail("OIDC_ENDPOINT_ORIGINS")
      if (!(extra_arr[i] in origin_seen)) {
        origin_seen[extra_arr[i]] = 1
        origins[++origin_count] = extra_arr[i]
      }
    }
  }
  for (i = 1; i <= origin_count; i++) {
    if (origins[i] == app_public_url) fail("OIDC_ENDPOINT_ORIGINS")
  }

  if (oidc_client_id ~ /[[:cntrl:]]/ || trim(oidc_client_id) == "") fail("OIDC_CLIENT_ID")
  if (oidc_audience ~ /[[:cntrl:]]/ || trim(oidc_audience) == "") fail("OIDC_AUDIENCE")
  if (oidc_scopes ~ /[[:cntrl:]]/) fail("OIDC_SCOPES")
  has_openid = 0
  scope_n = split(oidc_scopes, scope_arr, /[[:space:]]+/)
  for (i = 1; i <= scope_n; i++) {
    if (scope_arr[i] == "openid") {
      has_openid = 1
      break
    }
  }
  if (!has_openid) fail("OIDC_SCOPES")

  if (api_scheme != "http" && api_scheme != "https") fail("API_UPSTREAM_SCHEME")
  if (!valid_host(api_host)) fail("API_UPSTREAM_HOST")
  if (api_port !~ /^[0-9]+$/ || length(api_port) > 5 || (api_port + 0) < 1 || (api_port + 0) > 65535) {
    fail("API_UPSTREAM_PORT")
  }
  if (!valid_host(nginx_resolver)) fail("NGINX_RESOLVER")

  resolved_dns = (nginx_resolver == "auto") ? resolve_nameservers(ENVIRON["RESOLV_CONF"]) : nginx_resolver

  connect_src = "connect-src '\''self'\''"
  for (i = 1; i <= origin_count; i++) {
    connect_src = connect_src " " origins[i]
  }

  tls_directives = ""
  if (api_scheme == "https") {
    tls_directives = "\n" \
      "            proxy_ssl_server_name on;\n" \
      "            proxy_ssl_name " api_host ";\n" \
      "            proxy_ssl_verify on;\n" \
      "            proxy_ssl_verify_depth 3;\n" \
      "            proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;"
  }

  out_dir = ENVIRON["OUT_DIR"]
  config_path = out_dir "/config.json"
  nginx_out_path = out_dir "/nginx.conf"

  json = "{\n" \
    "  \"APP_PUBLIC_URL\": \"" json_escape(app_public_url) "\",\n" \
    "  \"OIDC_ISSUER\": \"" json_escape(oidc_issuer) "\",\n" \
    "  \"OIDC_CLIENT_ID\": \"" json_escape(oidc_client_id) "\",\n" \
    "  \"OIDC_AUDIENCE\": \"" json_escape(oidc_audience) "\",\n" \
    "  \"OIDC_SCOPES\": \"" json_escape(oidc_scopes) "\"\n" \
    "}"
  printf "%s\n", json > config_path
  close(config_path)

  tmpl = ENVIRON["NGINX_TEMPLATE"]
  content = ""
  first = 1
  while ((rc = (getline line < tmpl)) > 0) {
    content = (first ? line : content "\n" line)
    first = 0
  }
  close(tmpl)
  if (rc < 0 || first) {
    printf "Failed to read Nginx template: %s\n", tmpl > "/dev/stderr"
    exit 1
  }

  content = replace_all(content, "__OIDC_CONNECT_SRC__", connect_src)
  content = replace_all(content, "__NGINX_RESOLVER__", resolved_dns)
  content = replace_all(content, "__API_UPSTREAM_SERVER__", api_host ":" api_port)
  content = replace_all(content, "__API_UPSTREAM_SCHEME__", api_scheme)
  content = replace_all(content, "__API_UPSTREAM_HOST__", api_host)
  content = replace_all(content, "__API_UPSTREAM_TLS__", tls_directives)

  printf "%s\n", content > nginx_out_path
  close(nginx_out_path)
}
'

if [ "${RENDER_ONLY:-0}" = "1" ]; then
  exit 0
fi

exec nginx -c "${OUT_DIR}/nginx.conf" -g 'daemon off;'

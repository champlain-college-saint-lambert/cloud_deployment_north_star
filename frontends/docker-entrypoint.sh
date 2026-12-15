#!/bin/sh
set -eu

CONF="/etc/nginx/nginx.conf"
if grep -q '__RUNTIME_RESOLVER__' "$CONF"; then
  # Prefer IPv4 nameservers from /etc/resolv.conf (ACA internal CoreDNS); fall back to IPv6 or Docker default.
  RESOLVERS="$(awk '/^nameserver[[:space:]]+/ && $2 !~ /:/ { printf "%s ", $2 }' /etc/resolv.conf | sed 's/ $//')"
  if [ -z "$RESOLVERS" ]; then
    RESOLVERS="$(awk '/^nameserver[[:space:]]+/ { ip = $2; sub(/%.*/, "", ip); if (index(ip, ":") > 0) ip = "[" ip "]"; printf "%s ", ip }' /etc/resolv.conf | sed 's/ $//')"
  fi
  if [ -z "$RESOLVERS" ]; then
    RESOLVERS="127.0.0.11"
  fi
  sed "s/__RUNTIME_RESOLVER__/${RESOLVERS}/g" "$CONF" > /tmp/nginx.conf
  CONF="/tmp/nginx.conf"
fi

exec nginx -c "$CONF" -g 'daemon off;'

#!/usr/bin/env bash
# ==============================================================================
# Grant Azure SQL Database Access to a User-Assigned Managed Identity WITHOUT
# Requiring Microsoft Entra 'Directory Readers' Permissions.
# ==============================================================================
# On school-managed Entra ID tenants, `CREATE USER [...] FROM EXTERNAL PROVIDER`
# fails because Azure SQL cannot call Microsoft Graph without Directory Readers.
# Computing the binary SID directly from the Managed Identity's Client ID and
# using `WITH SID = 0x..., TYPE = E` bypasses Graph lookups completely.
#
# Usage:
#   ./scripts/grant-sql-mi-access.sh \
#     --server sql-oidcdemo-dev-abc123.database.windows.net \
#     --database oidcdemodb \
#     --identity-name id-oidcdemo-dev-abc123-backend \
#     --client-id 11111111-2222-3333-4444-555555555555 \
#     [--execute]

set -euo pipefail

SQL_SERVER=""
SQL_DATABASE=""
IDENTITY_NAME=""
CLIENT_ID=""
ROLES="db_datareader,db_datawriter"
EXECUTE=false

usage() {
  cat <<'EOF'
Usage: grant-sql-mi-access.sh --server <fqdn> --database <name> --identity-name <uami-name> --client-id <uuid> [--roles "db_datareader,db_datawriter"] [--execute]

By default prints the exact idempotent T-SQL script. Pass --execute to run it via sqlcmd using ActiveDirectoryDefault.
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --server) SQL_SERVER="${2:-}"; shift 2 ;;
    --database) SQL_DATABASE="${2:-}"; shift 2 ;;
    --identity-name) IDENTITY_NAME="${2:-}"; shift 2 ;;
    --client-id) CLIENT_ID="${2:-}"; shift 2 ;;
    --roles) ROLES="${2:-}"; shift 2 ;;
    --execute) EXECUTE=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

if [[ -z "$SQL_SERVER" || -z "$SQL_DATABASE" || -z "$IDENTITY_NAME" || -z "$CLIENT_ID" ]]; then
  usage
fi

if [[ ! "$IDENTITY_NAME" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "Error: --identity-name contains unsupported characters." >&2
  exit 1
fi

SID_HEX="$(python3 - "$CLIENT_ID" <<'PY'
import sys, uuid
try:
    u = uuid.UUID(sys.argv[1])
except ValueError as exc:
    sys.stderr.write(f"Invalid UUID for --client-id: {exc}\n")
    sys.exit(1)
print("0x" + u.bytes_le.hex().upper())
PY
)"

SQL_SCRIPT="IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'${IDENTITY_NAME}')
BEGIN
    CREATE USER [${IDENTITY_NAME}] WITH SID = ${SID_HEX}, TYPE = E;
END;
"

IFS=',' read -r -a ROLE_ARRAY <<< "$ROLES"
for role in "${ROLE_ARRAY[@]}"; do
  role_trimmed="$(echo "$role" | xargs)"
  if [[ ! "$role_trimmed" =~ ^[a-z_]+$ ]]; then
    echo "Error: Invalid SQL database role '${role_trimmed}'." >&2
    exit 1
  fi
  SQL_SCRIPT+="ALTER ROLE [${role_trimmed}] ADD MEMBER [${IDENTITY_NAME}];
"
done

if [[ "$EXECUTE" == "true" ]]; then
  if ! command -v sqlcmd >/dev/null 2>&1; then
    echo "Error: go-sqlcmd (sqlcmd) is required for --execute. Omit --execute to print the T-SQL." >&2
    exit 1
  fi
  echo "==> Executing passwordless Entra ID SQL grant on ${SQL_SERVER}/${SQL_DATABASE}..."
  sqlcmd -S "$SQL_SERVER" -d "$SQL_DATABASE" --authentication-method ActiveDirectoryDefault -Q "$SQL_SCRIPT"
  echo "==> Done."
else
  echo "-- Run connected to ${SQL_SERVER}/${SQL_DATABASE} as the Entra SQL Administrator:"
  echo "$SQL_SCRIPT"
fi

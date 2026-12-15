#!/usr/bin/env bash
# ==============================================================================
# One-Time Idempotent Azure Bootstrap for OpenTofu Remote State, Client-Side
# Key Vault State Encryption, and Passwordless GitHub Actions OIDC.
# ==============================================================================
# Designed to work even on locked-down college student accounts (Azure for
# Students): uses a User-Assigned Managed Identity + Federated Identity
# Credential instead of an Entra ID App Registration (zero tenant admin needed).
#
# Usage:
#   ./scripts/bootstrap-azure.sh \
#     --env development \
#     --repo owner/cloud_deployment_north_star \
#     [--location francecentral] \
#     [--rg-location canadacentral] \
#     [--project oidcdemo]
#
# Production is locked exclusively to 'canadacentral'. Development defaults to
# 'canadacentral' and accepts --location / --rg-location when Azure for Students
# and college management-group policies assign different allowed regions.

set -euo pipefail

ENVIRONMENT=""
LOCATION="canadacentral"
RG_LOCATION="canadacentral"
GITHUB_REPO=""
PROJECT="oidcdemo"

usage() {
  cat <<'EOF'
Usage: bootstrap-azure.sh --env <development|production> --repo <owner/repo> [--location <region>] [--rg-location <region>] [--project <short-name>]

Options:
  --env          Target environment: development or production
  --repo         GitHub repository in owner/repo format (used to bind OIDC federated credential)
  --location     Azure region for resources (default: canadacentral; locked to canadacentral in production)
  --rg-location  Azure region for the Resource Group metadata (default: canadacentral; useful when a college
                 management group restricts Resource Groups to Canada while Azure for Students restricts resources elsewhere)
  --project      Short lowercase alphanumeric project name (default: oidcdemo)
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENVIRONMENT="${2:-}"; shift 2 ;;
    --location) LOCATION="${2:-}"; shift 2 ;;
    --rg-location) RG_LOCATION="${2:-}"; shift 2 ;;
    --repo) GITHUB_REPO="${2:-}"; shift 2 ;;
    --project) PROJECT="${2:-}"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

if [[ "$ENVIRONMENT" != "development" && "$ENVIRONMENT" != "production" ]]; then
  echo "Error: --env must be 'development' or 'production'." >&2
  usage
fi

if [[ "$ENVIRONMENT" == "production" && ( "$LOCATION" != "canadacentral" || "$RG_LOCATION" != "canadacentral" ) ]]; then
  echo "Error: Production deployments are restricted exclusively to 'canadacentral'." >&2
  exit 1
fi

if [[ -z "$GITHUB_REPO" ]]; then
  echo "Error: --repo is required." >&2
  usage
fi

if [[ ! "$PROJECT" =~ ^[a-z0-9]{3,10}$ ]]; then
  echo "Error: --project must be 3-10 lowercase alphanumeric characters." >&2
  exit 1
fi

if [[ ! "$GITHUB_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo "Error: --repo must be in owner/repo format." >&2
  exit 1
fi

if ! command -v az >/dev/null 2>&1; then
  echo "Error: Azure CLI (az) is required. Install from https://learn.microsoft.com/cli/azure/install-azure-cli" >&2
  exit 1
fi

echo "==> Checking active Azure CLI session..."
SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
SUBSCRIPTION_NAME="$(az account show --query name -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"
CALLER_OBJECT_ID="$(az ad signed-in-user show --query id -o tsv 2>/dev/null || true)"
if [[ -z "$CALLER_OBJECT_ID" ]]; then
  echo "Warning: Could not resolve signed-in user via Microsoft Graph (common on restricted Entra tenants)."
  echo "Attempting fallback lookup via access token claims..."
  CALLER_OBJECT_ID="$(az account get-access-token --query accessToken -o tsv | python3 -c '
import base64, json, sys
tok = sys.stdin.read().strip().split(".")[1]
tok += "=" * (-len(tok) % 4)
print(json.loads(base64.urlsafe_b64decode(tok)).get("oid", ""))
')"
fi

echo "    Subscription : ${SUBSCRIPTION_NAME} (${SUBSCRIPTION_ID})"
echo "    Tenant ID    : ${TENANT_ID}"
echo "    Caller OID   : ${CALLER_OBJECT_ID}"

echo ""
echo "==> Preflight 1: Checking Azure Policy region restrictions (resources & resource groups)..."
ALLOWED_RESOURCE_REGIONS="$(az policy assignment list --query "[?parameters.listOfAllowedLocations.value != null && !contains(policyDefinitionId, 'e765b5de-1225-4ba3-bd56-1ac6695af988')].parameters.listOfAllowedLocations.value[]" -o tsv 2>/dev/null || true)"
ALLOWED_RG_REGIONS="$(az policy assignment list --query "[?parameters.listOfAllowedLocations.value != null && contains(policyDefinitionId, 'e765b5de-1225-4ba3-bd56-1ac6695af988')].parameters.listOfAllowedLocations.value[]" -o tsv 2>/dev/null || true)"

if [[ -n "$ALLOWED_RG_REGIONS" ]]; then
  echo "    Policy-restricted Resource Group regions detected:"
  while IFS= read -r region; do
    [[ -n "$region" ]] && printf '      - %s\n' "$region"
  done <<< "$ALLOWED_RG_REGIONS"
  if ! grep -iqx "$RG_LOCATION" <<< "$ALLOWED_RG_REGIONS"; then
    echo "Error: Resource Group region '${RG_LOCATION}' is NOT allowed. Pass --rg-location with one of the regions above." >&2
    exit 1
  fi
  echo "    OK: Resource Group region '${RG_LOCATION}' is allowed."
fi

if [[ -n "$ALLOWED_RESOURCE_REGIONS" ]]; then
  echo "    Policy-restricted Resource regions detected:"
  while IFS= read -r region; do
    [[ -n "$region" ]] && printf '      - %s\n' "$region"
  done <<< "$ALLOWED_RESOURCE_REGIONS"
  if ! grep -iqx "$LOCATION" <<< "$ALLOWED_RESOURCE_REGIONS"; then
    echo "Error: Resource region '${LOCATION}' is NOT in your subscription's Allowed locations policy." >&2
    echo "Re-run with --location <allowed-region> (keeping --rg-location ${RG_LOCATION})." >&2
    exit 1
  fi
  echo "    OK: Resource region '${LOCATION}' is allowed."
else
  echo "    No resource-level Allowed locations policy detected."
fi

echo ""
echo "==> Preflight 2: Verifying subscription RBAC assignment permissions..."
CALLER_ROLES="$(az role assignment list --assignee "$CALLER_OBJECT_ID" --scope "/subscriptions/${SUBSCRIPTION_ID}" --query "[].roleDefinitionName" -o tsv 2>/dev/null || true)"
if echo "$CALLER_ROLES" | grep -Eq '^(Owner|User Access Administrator)$'; then
  echo "    OK: Caller holds Owner or User Access Administrator on subscription."
else
  echo "Warning: Could not confirm Owner / User Access Administrator on subscription."
  echo "If a school management group denies Microsoft.Authorization/roleAssignments/write, role assignment steps below will fail."
fi

echo ""
echo "==> Registering minimal required Azure Resource Providers..."
PROVIDERS=(
  Microsoft.App
  Microsoft.ContainerRegistry
  Microsoft.KeyVault
  Microsoft.ManagedIdentity
  Microsoft.Network
  Microsoft.OperationalInsights
  Microsoft.Sql
  Microsoft.Storage
)
if [[ "$ENVIRONMENT" == "production" ]]; then
  PROVIDERS+=(Microsoft.AlertsManagement Microsoft.Consumption Microsoft.Insights)
fi
for provider in "${PROVIDERS[@]}"; do
  state="$(az provider show --namespace "$provider" --query registrationState -o tsv 2>/dev/null || echo "NotRegistered")"
  if [[ "$state" != "Registered" ]]; then
    echo "    Registering ${provider}..."
    az provider register --namespace "$provider" --wait >/dev/null
  fi
done

# Deterministic globally-unique suffix derived from Subscription ID + environment (idempotent re-runs!).
SUFFIX="$(python3 - "$SUBSCRIPTION_ID" "$ENVIRONMENT" <<'PY'
import hashlib, sys
print(hashlib.sha256(f"{sys.argv[1]}-{sys.argv[2]}".encode()).hexdigest()[:6])
PY
)"
ENV_SHORT="dev"
STORAGE_SKU="Standard_LRS"
KV_EXTRA_ARGS=()
KV_RETENTION="7"
if [[ "$ENVIRONMENT" == "production" ]]; then
  ENV_SHORT="prod"
  STORAGE_SKU="Standard_GRS"
  KV_EXTRA_ARGS=(--enable-purge-protection true)
  KV_RETENTION="90"
fi

STATE_RG="rg-${PROJECT}-tfstate-${ENV_SHORT}"
STATE_SA="st${PROJECT}${ENV_SHORT}${SUFFIX}"
STATE_CONTAINER="tfstate"
STATE_KV="kv-${PROJECT:0:8}-st-${SUFFIX}"
STATE_KEY_NAME="tofu-state-${ENVIRONMENT}"
GH_IDENTITY="id-${PROJECT}-gh-${ENV_SHORT}"

echo ""
echo "==> Creating bootstrap Resource Group: ${STATE_RG} (region: ${RG_LOCATION})"
az group create \
  --name "$STATE_RG" \
  --location "$RG_LOCATION" \
  --tags project="$PROJECT" environment="$ENVIRONMENT" managed_by="bootstrap-script" \
  -o none

echo "==> Creating hardened OpenTofu State Storage Account: ${STATE_SA}"
if ! az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" >/dev/null 2>&1; then
  az storage account create \
    --name "$STATE_SA" \
    --resource-group "$STATE_RG" \
    --location "$LOCATION" \
    --sku "$STORAGE_SKU" \
    --kind StorageV2 \
    --min-tls-version TLS1_2 \
    --https-only true \
    --allow-blob-public-access false \
    --allow-shared-key-access false \
    --default-action Allow \
    -o none
fi

az storage account blob-service-properties update \
  --account-name "$STATE_SA" \
  --resource-group "$STATE_RG" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 14 \
  --enable-container-delete-retention true \
  --container-delete-retention-days 14 \
  -o none

STATE_SA_ID="$(az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" --query id -o tsv)"

echo "==> Granting caller temporary Storage Blob Data Contributor to create state container..."
az role assignment create \
  --assignee-object-id "$CALLER_OBJECT_ID" \
  --assignee-principal-type User \
  --role "Storage Blob Data Contributor" \
  --scope "$STATE_SA_ID" \
  -o none 2>/dev/null || true

echo "==> Ensuring blob container '${STATE_CONTAINER}' exists (waiting for RBAC propagation if needed)..."
for attempt in 1 2 3 4 5 6; do
  if az storage container create \
    --name "$STATE_CONTAINER" \
    --account-name "$STATE_SA" \
    --auth-mode login \
    -o none 2>/dev/null; then
    break
  fi
  echo "    Waiting for Storage RBAC propagation (attempt ${attempt}/6)..."
  sleep 10
done

echo "==> Creating State-Encryption Key Vault: ${STATE_KV}"
if ! az keyvault show --name "$STATE_KV" --resource-group "$STATE_RG" >/dev/null 2>&1; then
  az keyvault create \
    --name "$STATE_KV" \
    --resource-group "$STATE_RG" \
    --location "$LOCATION" \
    --sku standard \
    --enable-rbac-authorization true \
    --retention-days "$KV_RETENTION" \
    ${KV_EXTRA_ARGS[@]+"${KV_EXTRA_ARGS[@]}"} \
    -o none
fi

STATE_KV_ID="$(az keyvault show --name "$STATE_KV" --resource-group "$STATE_RG" --query id -o tsv)"
STATE_KV_URI="$(az keyvault show --name "$STATE_KV" --resource-group "$STATE_RG" --query properties.vaultUri -o tsv)"

echo "==> Granting caller Key Vault Crypto Officer to create wrapping key '${STATE_KEY_NAME}'..."
az role assignment create \
  --assignee-object-id "$CALLER_OBJECT_ID" \
  --assignee-principal-type User \
  --role "Key Vault Crypto Officer" \
  --scope "$STATE_KV_ID" \
  -o none 2>/dev/null || true

echo "==> Ensuring RSA-3072 state encryption key '${STATE_KEY_NAME}' exists..."
for attempt in 1 2 3 4 5 6; do
  if az keyvault key show --vault-name "$STATE_KV" --name "$STATE_KEY_NAME" >/dev/null 2>&1; then
    break
  fi
  if az keyvault key create \
    --vault-name "$STATE_KV" \
    --name "$STATE_KEY_NAME" \
    --kty RSA \
    --size 3072 \
    --ops wrapKey unwrapKey encrypt decrypt \
    -o none 2>/dev/null; then
    break
  fi
  echo "    Waiting for Key Vault RBAC propagation (attempt ${attempt}/6)..."
  sleep 10
done

echo "==> Creating GitHub Actions OIDC User-Assigned Managed Identity: ${GH_IDENTITY}"
az identity create \
  --name "$GH_IDENTITY" \
  --resource-group "$STATE_RG" \
  --location "$LOCATION" \
  -o none

GH_CLIENT_ID="$(az identity show --name "$GH_IDENTITY" --resource-group "$STATE_RG" --query clientId -o tsv)"
GH_PRINCIPAL_ID="$(az identity show --name "$GH_IDENTITY" --resource-group "$STATE_RG" --query principalId -o tsv)"

echo "==> Binding GitHub Actions OIDC Federated Credential to GitHub Environment '${ENVIRONMENT}'..."
# Binding specifically to the GitHub Environment ensures GitHub's Environment Protection Rules
# (Required Reviewers + Deployment Branch Policies) guard every Azure OIDC token exchange.
az identity federated-credential create \
  --name "github-env-${ENVIRONMENT}" \
  --identity-name "$GH_IDENTITY" \
  --resource-group "$STATE_RG" \
  --issuer "https://token.actions.githubusercontent.com" \
  --subject "repo:${GITHUB_REPO}:environment:${ENVIRONMENT}" \
  --audiences "api://AzureADTokenExchange" \
  -o none

echo "==> Assigning least-privilege RBAC roles to GitHub OIDC Managed Identity..."
az role assignment create \
  --assignee-object-id "$GH_PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" \
  --scope "$STATE_SA_ID" \
  -o none

az role assignment create \
  --assignee-object-id "$GH_PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Key Vault Crypto User" \
  --scope "$STATE_KV_ID" \
  -o none

# Contributor + User Access Administrator lets OpenTofu deploy resources & assign workload RBAC
# (AcrPull, Key Vault Secrets User) without granting full subscription Owner billing authority.
az role assignment create \
  --assignee-object-id "$GH_PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Contributor" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}" \
  -o none

az role assignment create \
  --assignee-object-id "$GH_PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "User Access Administrator" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}" \
  -o none

cat <<EOF

================================================================================
Bootstrap complete for environment: ${ENVIRONMENT}
================================================================================

1) Configure GitHub Environment '${ENVIRONMENT}' (Settings -> Environments -> ${ENVIRONMENT})
   Recommended protection: add Required Reviewers + restrict deployment branches to 'main'.

   Environment Variables (NOT sensitive, zero passwords/client secrets!):
     AZURE_CLIENT_ID                = ${GH_CLIENT_ID}
     AZURE_TENANT_ID                = ${TENANT_ID}
     AZURE_SUBSCRIPTION_ID          = ${SUBSCRIPTION_ID}
     AZURE_LOCATION                 = ${LOCATION}
     AZURE_RG_LOCATION              = ${RG_LOCATION}
     PROJECT_NAME                   = ${PROJECT}
     TFSTATE_RESOURCE_GROUP         = ${STATE_RG}
     TFSTATE_STORAGE_ACCOUNT        = ${STATE_SA}
     TFSTATE_CONTAINER              = ${STATE_CONTAINER}
     STATE_ENCRYPTION_KV_URI        = ${STATE_KV_URI}
     STATE_ENCRYPTION_KEY_NAME      = ${STATE_KEY_NAME}
     ENTRA_SQL_ADMIN_LOGIN          = ${GH_IDENTITY}
     ENTRA_SQL_ADMIN_OBJECT_ID      = ${GH_PRINCIPAL_ID}
     RUNNER_LABEL                   = ubuntu-latest

   (Production always enforces 'canadacentral'; Development uses AZURE_LOCATION + AZURE_RG_LOCATION.)

   Also configure OIDC application values in the GitHub Environment:
     Variables: OIDC_ISSUER, OIDC_CLIENT_ID, OIDC_AUDIENCE, OIDC_SCOPES, OIDC_ENDPOINT_ORIGINS
     Secret   : OIDC_ACCESS_TOKEN_CHECK
     (Production also requires Variable: BUDGET_CONTACT_EMAILS as JSON array, e.g. ["ops@example.com"])

2) Local backend config snippet (save as gitignored 'infra/environments/${ENVIRONMENT}/backend.hcl'):
     resource_group_name  = "${STATE_RG}"
     storage_account_name = "${STATE_SA}"
     container_name       = "${STATE_CONTAINER}"
     key                  = "${ENVIRONMENT}.terraform.tfstate"
     use_azuread_auth     = true
EOF

variable "subscription_id" {
  type        = string
  description = "Target Azure subscription ID (passed explicitly to azurerm/azapi providers instead of ARM_SUBSCRIPTION_ID to avoid opentofu#3520 with azure_vault encryption)."
  default     = null
}

variable "project_name" {
  type        = string
  description = "Short lowercase project identifier (3-10 alphanumeric chars)."
  default     = "oidcdemo"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project_name))
    error_message = "project_name must be 3-10 lowercase alphanumeric characters."
  }
}

variable "cost_profile" {
  type        = string
  description = "Client production cost/security profile tag ('small-shop' or 'security-premium')."
  default     = "security-premium"

  validation {
    condition     = contains(["small-shop", "security-premium"], var.cost_profile)
    error_message = "cost_profile must be small-shop or security-premium."
  }
}

variable "location" {
  type        = string
  description = "Customer Azure region (locked exclusively to canadacentral; Availability Zone-enabled with canadaeast as its paired region)."
  default     = "canadacentral"

  validation {
    condition     = var.location == "canadacentral"
    error_message = "Deployments are restricted exclusively to the 'canadacentral' region."
  }
}

# Used exclusively by OpenTofu's encryption.tf (omitted during standard TFLint runs).
# tflint-ignore: terraform_unused_declarations
variable "state_encryption_key_vault_uri" {
  type        = string
  description = "URI of the customer bootstrap Key Vault used by OpenTofu client-side state encryption."
}

# tflint-ignore: terraform_unused_declarations
variable "state_encryption_key_name" {
  type        = string
  description = "Dedicated Key Vault key name for encrypting the Production statefile."
  default     = "tofu-state-production"
}

variable "entra_sql_admin_login" {
  type        = string
  description = "Microsoft Entra ID group (recommended for Production) or user/Managed Identity acting as Azure SQL Admin."
}

variable "entra_sql_admin_object_id" {
  type        = string
  description = "Object ID of the Entra ID SQL administrator (defaults to current deployer if omitted)."
  default     = null
}

variable "deployer_principal_id" {
  type        = string
  description = "Optional Entra Object ID of the GitHub OIDC Managed Identity granted AcrPush (defaults to current caller)."
  default     = null
}

# --- Network & PaaS Isolation Controls ---

variable "network_isolation_mode" {
  type        = string
  description = "'private_endpoints' (Zero-Trust Private Link + Private DNS Zones; requires ACR Premium) or 'service_endpoints' (Small Shop)."
  default     = "private_endpoints"

  validation {
    condition     = contains(["private_endpoints", "service_endpoints"], var.network_isolation_mode)
    error_message = "network_isolation_mode must be private_endpoints or service_endpoints."
  }
}

variable "acr_sku" {
  type        = string
  description = "ACR SKU ('Premium' required for Private Endpoints, 'Basic' allowed only with service_endpoints)."
  default     = "Premium"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.acr_sku)
    error_message = "acr_sku must be Basic, Standard, or Premium."
  }
}

variable "acr_zone_redundancy_enabled" {
  type        = bool
  description = "Enable ACR zone redundancy (Premium SKU only)."
  default     = false
}

# --- Azure SQL Controls ---

variable "sql_sku_name" {
  type        = string
  description = "Azure SQL Database SKU in canadacentral ('Basic' ~CA$7/mo, 'S0' ~CA$22/mo flat, 'S1' ~CA$43/mo flat, or 'GP_S_Gen5_2' Serverless)."
  default     = "S1"
}

variable "sql_max_size_gb" {
  type        = number
  description = "Maximum SQL database size in GB."
  default     = 50
}

variable "sql_storage_account_type" {
  type        = string
  description = "SQL backup storage redundancy ('Local', 'Zone', or 'Geo' replicated to canadaeast)."
  default     = "Geo"
}

variable "sql_zone_redundant" {
  type        = bool
  description = "Enable SQL Database availability zone redundancy (requires General Purpose/Business Critical vCore SKU)."
  default     = false
}

variable "sql_auto_pause_delay_in_minutes" {
  type        = number
  description = "Auto-pause delay in minutes when using a GP_S_* Serverless SKU (60-10080, or -1 to disable)."
  default     = 60
}

variable "sql_pitr_retention_days" {
  type        = number
  description = "Point-in-Time Restore backup retention days (7-35)."
  default     = 35
}

variable "sql_enable_long_term_retention" {
  type        = bool
  description = "Enable Long-Term Retention (LTR) backups."
  default     = true
}

# --- Container Apps Scaling & Resilience ---

variable "aca_zone_redundancy_enabled" {
  type        = bool
  description = "Enable availability zone redundancy on the Container Apps Environment."
  default     = false
}

variable "frontend_min_replicas" {
  type        = number
  description = "Minimum frontend replicas (1 avoids cold starts; 0 maximizes savings; 2+ for HA)."
  default     = 1
}

variable "frontend_max_replicas" {
  type        = number
  description = "Maximum frontend replicas."
  default     = 6
}

variable "backend_min_replicas" {
  type        = number
  description = "Minimum backend replicas (1 avoids cold starts; 0 maximizes savings; 2+ for HA)."
  default     = 1
}

variable "backend_max_replicas" {
  type        = number
  description = "Maximum backend replicas."
  default     = 6
}

variable "enable_http_probes" {
  type        = bool
  description = "Enable /healthz and /api/health HTTP probes (set true once real images are deployed)."
  default     = false
}

# --- Observability & Key Vault ---

variable "log_retention_in_days" {
  type        = number
  description = "Log Analytics & Application Insights retention days."
  default     = 90
}

variable "log_daily_quota_gb" {
  type        = number
  description = "Log Analytics daily ingestion cap in GB (prevents runaway log bills; -1 disables cap)."
  default     = 2
}

variable "enable_application_insights" {
  type        = bool
  description = "Provision Application Insights for APM tracing and alerts."
  default     = true
}

variable "enable_diagnostics" {
  type        = bool
  description = "Enable audit/diagnostic logs on Key Vault, ACR, and Azure SQL."
  default     = true
}

variable "seed_key_vault_secrets" {
  type        = bool
  description = "Seed initial secrets into Key Vault via OpenTofu (requires VNet runner or allowlisted IP when Key Vault is private)."
  default     = false
}

variable "allowed_key_vault_ip_cidrs" {
  type        = list(string)
  description = "Optional IPv4 CIDRs allowed through Key Vault firewall (only effective in service_endpoints mode)."
  default     = []
}

variable "oidc_access_token_check_secret_uri" {
  type        = string
  description = "Optional versionless Key Vault secret URI for OIDC_ACCESS_TOKEN_CHECK."
  default     = null
}

# --- OIDC Settings ---

variable "app_public_url" {
  type        = string
  description = "Optional custom HTTPS public origin for the frontend Container App (defaults to the managed azurecontainerapps.io origin)."
  default     = null
}

variable "oidc_issuer" {
  type        = string
  description = "Exact trusted HTTPS OIDC discovery issuer."
  default     = "https://identity.example.invalid/"
}

variable "oidc_client_id" {
  type        = string
  description = "Public SPA OIDC client identifier."
  default     = "demo-spa"
}

variable "oidc_audience" {
  type        = string
  description = "Expected API OIDC audience."
  default     = "https://api.example.invalid"
}

variable "oidc_scopes" {
  type        = string
  description = "Space-separated OIDC scopes requested by the SPA (must include openid)."
  default     = "openid profile email"
}

variable "oidc_endpoint_origins" {
  type        = string
  description = "Optional space-separated additional HTTPS origins allowed in the frontend Content-Security-Policy."
  default     = ""
}

variable "oidc_access_token_check" {
  type        = string
  description = "Backend-only positive access-token validation rule."
  default     = "aud=https://api.example.invalid"
  sensitive   = true
}

# --- Budgets as Code (Enabled by Default in Production) ---

variable "enable_budget" {
  type        = bool
  description = "Enable Azure Consumption Budget alerts at 50%/80%/100% actual and 100% forecasted."
  default     = true
}

variable "budget_monthly_amount" {
  type        = number
  description = "Monthly budget threshold in CAD for Production cost alerts (subscription billing currency)."
  default     = 325
}

variable "budget_contact_emails" {
  type        = list(string)
  description = "Billing/ops email addresses receiving budget alert notifications."
}

# --- Optional Production Module: Scale-to-Zero VNet GitHub Runner (~CA$0 idle) ---

variable "enable_vnet_runner" {
  type        = bool
  description = "OPTIONAL: Provision a scale-to-zero Container Apps Job GitHub Actions runner inside the VNet (~CA$0 idle; ~CA$0.02-$0.07/job) for pushing to Private ACR."
  default     = false
}

variable "github_owner" {
  type        = string
  description = "GitHub org/user (required when enable_vnet_runner = true)."
  default     = ""
}

variable "github_repo" {
  type        = string
  description = "GitHub repository name (required when enable_vnet_runner = true)."
  default     = ""
}

variable "vnet_runner_label" {
  type        = string
  description = "GitHub Actions self-hosted runner label matched by workflow runs-on."
  default     = "azure-vnet-prod"
}

variable "vnet_runner_image" {
  type        = string
  description = "Container image URI for the ephemeral GitHub Actions runner (required when enable_vnet_runner = true)."
  default     = ""
}

variable "github_pat_key_vault_secret_id" {
  type        = string
  description = "Versionless Key Vault secret ID containing the fine-grained GitHub runner registration token (required when enable_vnet_runner = true)."
  default     = null
}

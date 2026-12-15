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

variable "location" {
  type        = string
  description = "Azure region (locked exclusively to canadacentral for Canadian data residency)."
  default     = "canadacentral"

  validation {
    condition     = var.location == "canadacentral"
    error_message = "Deployments are restricted exclusively to the 'canadacentral' region."
  }
}

variable "enable_sql" {
  type        = bool
  description = "Provision Azure SQL Server & Free Offer Database. Set false only if college region policies and Azure for Students SQL capacity restrictions leave zero overlapping regions."
  default     = true
}

variable "sql_location" {
  type        = string
  description = "Optional Azure region override for Azure SQL only when Azure for Students restricts SQL provisioning in canadacentral (defaults to var.location)."
  default     = null
}

# Used exclusively by OpenTofu's encryption.tf (omitted during standard TFLint runs).
# tflint-ignore: terraform_unused_declarations
variable "state_encryption_key_vault_uri" {
  type        = string
  description = "URI of the bootstrap Key Vault used by OpenTofu client-side state encryption (e.g., https://kv-tofu-xxxx.vault.azure.net/)."
}

# tflint-ignore: terraform_unused_declarations
variable "state_encryption_key_name" {
  type        = string
  description = "Dedicated Key Vault key name for encrypting the Development environment statefile."
  default     = "tofu-state-development"
}

variable "entra_sql_admin_login" {
  type        = string
  description = "Display name / UPN of the Entra ID SQL Server administrator (typically your school email or CI/CD Managed Identity name)."
}

variable "entra_sql_admin_object_id" {
  type        = string
  description = "Optional Entra Object ID for the SQL administrator (defaults to the current authenticated deployer principal)."
  default     = null
}

variable "deployer_principal_id" {
  type        = string
  description = "Optional Entra Object ID of the GitHub OIDC Managed Identity granted AcrPush (defaults to current caller)."
  default     = null
}

variable "sql_use_free_offer" {
  type        = bool
  description = "Use Azure SQL Database Free Offer (GP_S_Gen5_2, 100k vCore-s + 32 GB/mo free, AutoPause). Set false to fall back to Basic 5 DTU (~CA$7/mo)."
  default     = true
}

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
  description = "Backend-only positive access-token validation rule (stored in Key Vault when seed_key_vault_secrets = true)."
  default     = "aud=https://api.example.invalid"
  sensitive   = true
}

variable "seed_key_vault_secrets" {
  type        = bool
  description = "Let OpenTofu seed initial secrets into Key Vault (requires runner IP in allowed_key_vault_ip_cidrs when running outside the VNet)."
  default     = false
}

variable "oidc_access_token_check_secret_uri" {
  type        = string
  description = "Optional pre-seeded versionless Key Vault secret URI for OIDC_ACCESS_TOKEN_CHECK."
  default     = null
}

variable "allowed_key_vault_ip_cidrs" {
  type        = list(string)
  description = "Optional operator IPv4 CIDRs allowed through the Key Vault firewall for secret management."
  default     = []
}

variable "enable_http_probes" {
  type        = bool
  description = "Enable /healthz and /api/health HTTP probes (enable after app-deploy pushes the first application images)."
  default     = false
}

variable "enable_log_analytics" {
  type        = bool
  description = "Disabled by default in Development (CA$0/yr; Container Apps still supports live log streaming via `az containerapp logs show`)."
  default     = false
}

variable "enable_budget" {
  type        = bool
  description = "Keep false on Azure for Students (MS-AZR-0170P rejects Microsoft.Consumption budgets; Azure natively enforces the ~CA$140 / US$100 cap)."
  default     = false
}

variable "budget_monthly_amount" {
  type        = number
  description = "Monthly budget threshold in CAD (only used if enable_budget = true on a Canadian Pay-As-You-Go subscription)."
  default     = 25
}

variable "budget_contact_emails" {
  type        = list(string)
  description = "Alert emails (only required if enable_budget = true)."
  default     = []
}

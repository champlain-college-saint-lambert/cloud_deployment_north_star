variable "name" {
  type        = string
  description = "Globally unique Key Vault name (3-24 alphanumeric characters and hyphens)."

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.name))
    error_message = "Key Vault name must be 3-24 chars, start with a letter, and contain only letters, digits, and hyphens."
  }
}

variable "location" {
  type        = string
  description = "Azure region (restricted exclusively to canadacentral)."
  default     = "canadacentral"

  validation {
    condition     = var.location == "canadacentral"
    error_message = "Deployments are restricted exclusively to the 'canadacentral' region."
  }
}

variable "resource_group_name" {
  type        = string
  description = "Resource Group name."
}

variable "tenant_id" {
  type        = string
  description = "Microsoft Entra ID Tenant ID."
}

variable "sku_name" {
  type        = string
  description = "Key Vault SKU ('standard' or 'premium')."
  default     = "standard"

  validation {
    condition     = contains(["standard", "premium"], var.sku_name)
    error_message = "sku_name must be 'standard' or 'premium'."
  }
}

variable "soft_delete_retention_days" {
  type        = number
  description = "Soft-delete retention days (7-90). Use 7 for Development, 90 for Production."
  default     = 90

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "purge_protection_enabled" {
  type        = bool
  description = "Protect vault and secrets from permanent purge (recommended true in Production, false in ephemeral Development labs)."
  default     = true
}

variable "enable_private_endpoint" {
  type        = bool
  description = "Disable public network access and attach a Private Endpoint + Private DNS Zone."
  default     = false
}

variable "allowed_subnet_ids" {
  type        = list(string)
  description = "Subnet IDs allowed via VNet Service Endpoint when Private Endpoint is disabled."
  default     = []
}

variable "allowed_ip_cidrs" {
  type        = list(string)
  description = "Optional list of IPv4 CIDRs allowed through the Key Vault firewall (for operator/CI secret seeding)."
  default     = []
}

variable "private_endpoints_subnet_id" {
  type        = string
  description = "Private Endpoints subnet ID (required when enable_private_endpoint is true)."
  default     = null
}

variable "private_dns_zone_id" {
  type        = string
  description = "Private DNS Zone ID for privatelink.vaultcore.azure.net (required when enable_private_endpoint is true)."
  default     = null
}

variable "deployer_principal_id" {
  type        = string
  description = "Entra Object ID of the OpenTofu deployer principal (granted Key Vault Secrets Officer when initial_secrets is non-empty)."
  default     = null
}

variable "initial_secrets" {
  type        = map(string)
  description = "Optional map of initial secrets to seed into Key Vault (requires runner network reachability to Key Vault data plane)."
  default     = {}
  sensitive   = true
}

variable "secret_expiration_date" {
  type        = string
  description = "Optional RFC3339 expiration date applied to seeded secrets (recommended in Production for rotation hygiene)."
  default     = null
}

variable "enable_diagnostics" {
  type        = bool
  description = "Send Key Vault AuditEvent logs and metrics to Log Analytics."
  default     = false
}

variable "log_analytics_workspace_id" {
  type        = string
  description = "Log Analytics Workspace ID (required when enable_diagnostics is true)."
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Common resource tags."
  default     = {}
}

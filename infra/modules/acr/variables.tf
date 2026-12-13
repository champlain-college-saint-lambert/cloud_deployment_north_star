variable "name" {
  type        = string
  description = "Globally unique alphanumeric Azure Container Registry name (5-50 chars, lowercase)."

  validation {
    condition     = can(regex("^[a-z0-9]{5,50}$", var.name))
    error_message = "ACR name must be 5-50 lowercase alphanumeric characters with no hyphens."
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

variable "sku" {
  type        = string
  description = "ACR SKU ('Basic' ~CA$7/mo for Development/Small Shop, or 'Premium' ~CA$72/mo for Private Link in canadacentral)."
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "sku must be Basic, Standard, or Premium."
  }
}

variable "enable_private_endpoint" {
  type        = bool
  description = "Disable public network access and expose ACR exclusively inside the VNet via Private Endpoint (requires Premium SKU)."
  default     = false
}

variable "private_endpoints_subnet_id" {
  type        = string
  description = "Private Endpoints subnet ID (required when enable_private_endpoint is true)."
  default     = null
}

variable "private_dns_zone_id" {
  type        = string
  description = "Private DNS Zone ID for privatelink.azurecr.io (required when enable_private_endpoint is true)."
  default     = null
}

variable "zone_redundancy_enabled" {
  type        = bool
  description = "Enable availability zone redundancy (Premium SKU only)."
  default     = false
}

variable "retention_policy_in_days" {
  type        = number
  description = "Days to retain untagged manifests before purge (Premium SKU only)."
  default     = 14
}

variable "deployer_principal_id" {
  type        = string
  description = "Optional Entra Object ID of the CI/CD Managed Identity granted AcrPush."
  default     = null
}

variable "enable_diagnostics" {
  type        = bool
  description = "Send ACR login/repository audit logs and metrics to Log Analytics."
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

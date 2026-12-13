variable "server_name" {
  type        = string
  description = "Globally unique Azure SQL logical server name (lowercase letters, digits, hyphens)."

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.server_name))
    error_message = "SQL server name must be lowercase alphanumeric and hyphens (3-63 chars)."
  }
}

variable "database_name" {
  type        = string
  description = "Azure SQL Database name."
  default     = "appdb"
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

variable "entra_admin_login" {
  type        = string
  description = "Display name / UPN of the Microsoft Entra ID SQL administrator (user, group, or Managed Identity)."
}

variable "entra_admin_object_id" {
  type        = string
  description = "Object ID of the Microsoft Entra ID SQL administrator."
}

variable "sku_name" {
  type        = string
  description = "Azure SQL Database SKU (e.g., GP_S_Gen5_2 for Serverless/Free Offer, Basic, S0, GP_Gen5_2)."
  default     = "GP_S_Gen5_2"
}

variable "max_size_gb" {
  type        = number
  description = "Maximum database storage size in GB."
  default     = 32
}

variable "storage_account_type" {
  type        = string
  description = "Backup storage redundancy ('Local', 'Zone', or 'Geo')."
  default     = "Local"

  validation {
    condition     = contains(["Local", "Zone", "Geo", "GeoZone"], var.storage_account_type)
    error_message = "storage_account_type must be Local, Zone, Geo, or GeoZone."
  }
}

variable "zone_redundant" {
  type        = bool
  description = "Enable availability zone redundancy (supported on General Purpose / Business Critical vCore tiers)."
  default     = false
}

variable "free_limit_enabled" {
  type        = bool
  description = "Enable the Azure SQL Database Free Offer (100,000 vCore-s/mo + 32 GB storage; requires GP_S_Gen5_* SKU)."
  default     = false
}

variable "free_limit_exhaustion_behavior" {
  type        = string
  description = "Behavior when monthly free limit is exhausted ('AutoPause' prevents unexpected charges; 'BillOverUsage' bills PAYG)."
  default     = "AutoPause"

  validation {
    condition     = contains(["AutoPause", "BillOverUsage"], var.free_limit_exhaustion_behavior)
    error_message = "free_limit_exhaustion_behavior must be AutoPause or BillOverUsage."
  }
}

variable "auto_pause_delay_in_minutes" {
  type        = number
  description = "Serverless auto-pause delay in minutes (60-10080, or -1 to disable auto-pause)."
  default     = 60
}

variable "min_capacity" {
  type        = number
  description = "Minimum vCores for Serverless compute (e.g., 0.5)."
  default     = 0.5
}

variable "pitr_retention_days" {
  type        = number
  description = "Point-in-Time Restore backup retention days (7-35)."
  default     = 7

  validation {
    condition     = var.pitr_retention_days >= 7 && var.pitr_retention_days <= 35
    error_message = "pitr_retention_days must be between 7 and 35."
  }
}

variable "backup_interval_in_hours" {
  type        = number
  description = "Differential backup frequency in hours (12 or 24)."
  default     = 24

  validation {
    condition     = contains([12, 24], var.backup_interval_in_hours)
    error_message = "backup_interval_in_hours must be 12 or 24."
  }
}

variable "enable_long_term_retention" {
  type        = bool
  description = "Enable Long-Term Retention (LTR) backups for compliance/recovery."
  default     = false
}

variable "ltr_weekly_retention" {
  type        = string
  description = "ISO 8601 duration for weekly LTR backups (e.g., P4W)."
  default     = "P4W"
}

variable "ltr_monthly_retention" {
  type        = string
  description = "ISO 8601 duration for monthly LTR backups (e.g., P12M)."
  default     = "P12M"
}

variable "ltr_yearly_retention" {
  type        = string
  description = "ISO 8601 duration for yearly LTR backups (e.g., P5Y)."
  default     = "P1Y"
}

variable "enable_service_endpoints" {
  type        = bool
  description = "Allow access from allowed_subnet_id via VNet Service Endpoint (when Private Endpoint is disabled)."
  default     = false
}

variable "allowed_subnet_id" {
  type        = string
  description = "Subnet ID allowed via VNet Service Endpoint."
  default     = null
}

variable "enable_private_endpoint" {
  type        = bool
  description = "Disable public network access and attach a Private Endpoint + Private DNS Zone."
  default     = false
}

variable "private_endpoints_subnet_id" {
  type        = string
  description = "Private Endpoints subnet ID (required when enable_private_endpoint is true)."
  default     = null
}

variable "private_dns_zone_id" {
  type        = string
  description = "Private DNS Zone ID for privatelink.database.windows.net."
  default     = null
}

variable "enable_diagnostics" {
  type        = bool
  description = "Enable SQL auditing and diagnostic settings to Log Analytics."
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

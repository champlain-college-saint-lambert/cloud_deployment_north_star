variable "name_prefix" {
  type        = string
  description = "Short prefix for observability resources."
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

variable "enable_log_analytics" {
  type        = bool
  description = "Provision a Log Analytics Workspace (disable in Development for $0 streaming-only Container Apps logs)."
  default     = true
}

variable "retention_in_days" {
  type        = number
  description = "Log Analytics and Application Insights retention in days (30 days included free)."
  default     = 30

  validation {
    condition     = var.retention_in_days >= 30 && var.retention_in_days <= 730
    error_message = "retention_in_days must be between 30 and 730."
  }
}

variable "daily_quota_gb" {
  type        = number
  description = "Daily ingestion cap in GB to prevent runaway logging charges (Azure minimum is 0.023 GB/day; -1 disables cap)."
  default     = 0.023

  validation {
    condition     = var.daily_quota_gb == -1 || var.daily_quota_gb >= 0.023
    error_message = "daily_quota_gb must be -1 (unlimited) or at least 0.023 GB/day (Azure platform minimum)."
  }
}

variable "enable_application_insights" {
  type        = bool
  description = "Provision a workspace-based Application Insights instance."
  default     = false
}

variable "tags" {
  type        = map(string)
  description = "Common resource tags."
  default     = {}
}

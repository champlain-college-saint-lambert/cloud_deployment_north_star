variable "enabled" {
  type        = bool
  description = "Enable Azure Consumption Budget as Code. Keep false on Azure for Students (MS-AZR-0170P does not support Microsoft.Consumption budgets)."
  default     = false
}

variable "name_prefix" {
  type        = string
  description = "Short prefix for budget and Action Group resources."
}

variable "resource_group_name" {
  type        = string
  description = "Resource Group name (hosts the Action Group)."
}

variable "resource_group_id" {
  type        = string
  description = "Resource Group ID monitored by the Consumption Budget."
}

variable "monthly_amount" {
  type        = number
  description = "Monthly spending threshold in the subscription's billing currency."
  default     = 100

  validation {
    condition     = var.monthly_amount > 0
    error_message = "monthly_amount must be greater than 0."
  }
}

variable "contact_emails" {
  type        = list(string)
  description = "Email addresses notified at 50%, 80%, 100% actual and 100% forecasted spend."
  default     = []
}

variable "start_date" {
  type        = string
  description = "Optional UTC first-of-month RFC3339 start date (auto-pinned via time_static when null)."
  default     = null
}

variable "end_date" {
  type        = string
  description = "Optional RFC3339 budget end date."
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Common resource tags."
  default     = {}
}

variable "enabled" {
  type        = bool
  description = "Enable optional scale-to-zero VNet-hosted GitHub Actions runner Container Apps Job (~CA$0 idle)."
  default     = false
}

variable "name_prefix" {
  type        = string
  description = "Short prefix for runner resources."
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

variable "container_app_environment_id" {
  type        = string
  description = "VNet-integrated Container Apps Environment ID."
}

variable "acr_id" {
  type        = string
  description = "ACR resource ID."
}

variable "acr_login_server" {
  type        = string
  description = "ACR login server FQDN."
}

variable "key_vault_id" {
  type        = string
  description = "Key Vault ID storing the runner registration token secret."
}

variable "github_owner" {
  type        = string
  description = "GitHub organization or username."
  default     = ""
}

variable "github_repo" {
  type        = string
  description = "GitHub repository name."
  default     = ""
}

variable "runner_label" {
  type        = string
  description = "Self-hosted GitHub Actions runner label matched by workflow runs-on."
  default     = "azure-vnet-prod"
}

variable "runner_image" {
  type        = string
  description = "Container image URI for the ephemeral GitHub Actions runner (e.g., hosted in your ACR)."
  default     = ""
}

variable "github_pat_key_vault_secret_id" {
  type        = string
  description = "Versionless Key Vault secret ID holding a fine-grained GitHub token for ephemeral runner registration."
  default     = null
}

variable "max_executions" {
  type        = number
  description = "Maximum concurrent ephemeral runner executions."
  default     = 4
}

variable "replica_timeout_in_seconds" {
  type        = number
  description = "Maximum runtime per workflow job in seconds."
  default     = 1800
}

variable "cpu" {
  type        = number
  description = "vCPU allocated per runner execution."
  default     = 2.0
}

variable "memory" {
  type        = string
  description = "Memory allocated per runner execution."
  default     = "4Gi"
}

variable "tags" {
  type        = map(string)
  description = "Common resource tags."
  default     = {}
}

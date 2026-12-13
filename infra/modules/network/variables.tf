variable "name_prefix" {
  type        = string
  description = "Short, lowercase prefix used to name network resources."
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

variable "vnet_address_space" {
  type        = string
  description = "CIDR block for the Virtual Network."
  default     = "10.20.0.0/16"
}

variable "container_apps_subnet_cidr" {
  type        = string
  description = "CIDR block for the delegated Container Apps Environment subnet (minimum /27; /23 recommended)."
  default     = "10.20.0.0/23"
}

variable "private_endpoints_subnet_cidr" {
  type        = string
  description = "CIDR block for the Private Endpoints subnet."
  default     = "10.20.4.0/24"
}

variable "enable_service_endpoints" {
  type        = bool
  description = "Enable free Microsoft.Sql and Microsoft.KeyVault VNet Service Endpoints on the Container Apps subnet."
  default     = false
}

variable "enable_private_endpoints" {
  type        = bool
  description = "Create a Private Endpoints subnet and Private DNS Zones for ACR, Key Vault, and Azure SQL."
  default     = false
}

variable "tags" {
  type        = map(string)
  description = "Common tags applied to all resources."
  default     = {}
}

terraform {
  required_version = "= 1.13.11"

  required_providers {
    azapi = {
      source  = "azure/azapi"
      version = "= 2.14.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.16.0"
    }
  }
}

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
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }

  # Hardened Azure Blob backend owned by the customer (zero HCP Terraform / HashiCorp Cloud dependency).
  # Shared storage keys are disabled; authentication uses Microsoft Entra ID RBAC + GitHub OIDC.
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azapi" {
  subscription_id = var.subscription_id
}

provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.AlertsManagement",
    "Microsoft.App",
    "Microsoft.Consumption",
    "Microsoft.ContainerRegistry",
    "Microsoft.Insights",
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.Sql",
  ]

  features {
    key_vault {
      # Production safety: never purge soft-deleted vaults automatically on destroy.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }

    resource_group {
      # Prevent accidental deletion of a non-empty customer production resource group.
      prevent_deletion_if_contains_resources = true
    }
  }
}

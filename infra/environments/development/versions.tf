terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13.0"
    }
  }

  # Remote state lives in your own hardened Azure Storage Account (no HCP Terraform / HashiCorp Cloud).
  # Storage Account keys are disabled; authentication uses Microsoft Entra ID RBAC + GitHub OIDC.
  # Supply resource_group_name, storage_account_name, container_name, and key via `-backend-config`.
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azurerm" {
  # AzureRM v5 defaults resource_provider_registrations to "none", avoiding policy failures
  # on school-managed Azure for Students subscriptions by registering only required namespaces.
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.App",
    "Microsoft.ContainerRegistry",
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.Sql",
  ]

  features {
    key_vault {
      # Development lab convenience: allow clean teardown & name reclamation on `tofu destroy`.
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }

    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

# OPTIONAL Production Module: Scale-to-Zero VNet-Hosted GitHub Actions Runner (Container Apps Job)
#
# Cost & Security Trade-off Summary:
# - Estimated Cost: ~CA$0.00/month when idle (scales strictly to 0 executions when no jobs are queued).
#   During active runs on the Consumption profile in canadacentral: ~CA$0.000034/vCPU-s + ~CA$0.000004/GiB-s
#   (roughly CA$0.02-$0.07 per 5-minute build/deploy job).
#   Compare with GitHub-hosted VNet-integrated larger runners, which require GitHub Team/Enterprise
#   licensing + per-minute runner billing.
# - Security Benefit: Executes inside the VNet-integrated Container Apps Environment so GitHub Actions
#   can push images to a Private Endpoint ACR (`public_network_access_enabled = false`), seed Private
#   Key Vault secrets, and run Private Azure SQL schema migrations with ZERO public network exposure.
# - Operational Note: Requires building/hosting a hardened ephemeral GitHub Actions runner container
#   image (e.g., based on Microsoft's official ACA GitHub runner sample) and storing a fine-grained
#   GitHub token (Administration: Read & Write on repo for runner registration) in Key Vault.

resource "azurerm_user_assigned_identity" "this" {
  count               = var.enabled ? 1 : 0
  name                = "id-${var.name_prefix}-gh-runner"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "acr_pull" {
  count                = var.enabled ? 1 : 0
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.this[0].principal_id
}

resource "azurerm_role_assignment" "acr_push" {
  count                = var.enabled ? 1 : 0
  scope                = var.acr_id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.this[0].principal_id
}

resource "azurerm_role_assignment" "kv_secrets_user" {
  count                = var.enabled ? 1 : 0
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.this[0].principal_id
}

resource "azurerm_container_app_job" "this" {
  count                        = var.enabled ? 1 : 0
  name                         = "caj-${var.name_prefix}-gh-runner"
  location                     = var.location
  resource_group_name          = var.resource_group_name
  container_app_environment_id = var.container_app_environment_id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = var.replica_timeout_in_seconds
  replica_retry_limit          = 0
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this[0].id]
  }

  registry {
    server   = var.acr_login_server
    identity = azurerm_user_assigned_identity.this[0].id
  }

  secret {
    name                = "github-pat"
    key_vault_secret_id = var.github_pat_key_vault_secret_id
    identity            = azurerm_user_assigned_identity.this[0].id
  }

  event_trigger_config {
    parallelism              = 1
    replica_completion_count = 1

    scale {
      min_executions              = 0
      max_executions              = var.max_executions
      polling_interval_in_seconds = 30

      rules {
        name             = "github-runner"
        custom_rule_type = "github-runner"

        metadata = {
          githubAPIURL              = "https://api.github.com"
          owner                     = var.github_owner
          repos                     = var.github_repo
          runnerScope               = "repo"
          targetWorkflowQueueLength = "1"
          labels                    = var.runner_label
        }

        authentication {
          secret_name       = "github-pat"
          trigger_parameter = "personalAccessToken"
        }
      }
    }
  }

  template {
    container {
      name   = "github-runner"
      image  = var.runner_image
      cpu    = var.cpu
      memory = var.memory

      env {
        name        = "GITHUB_PAT"
        secret_name = "github-pat"
      }

      env {
        name  = "GH_URL"
        value = "https://github.com/${var.github_owner}/${var.github_repo}"
      }

      env {
        name  = "RUNNER_LABELS"
        value = var.runner_label
      }

      env {
        name  = "REGISTRATION_TOKEN_API_URL"
        value = "https://api.github.com/repos/${var.github_owner}/${var.github_repo}/actions/runners/registration-token"
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.acr_pull,
    azurerm_role_assignment.acr_push,
    azurerm_role_assignment.kv_secrets_user,
  ]

  lifecycle {
    precondition {
      condition     = var.github_owner != "" && var.github_repo != "" && var.github_pat_key_vault_secret_id != null && var.runner_image != ""
      error_message = "Enabling the optional VNet GitHub Runner requires github_owner, github_repo, runner_image, and github_pat_key_vault_secret_id."
    }
  }
}

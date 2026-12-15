locals {
  use_kv_oidc_secret = var.oidc_access_token_check_secret_id != null
  frontend_app_name  = "ca-${var.name_prefix}-frontend"
  frontend_public_url = coalesce(
    var.app_public_url,
    "https://${local.frontend_app_name}.${azurerm_container_app_environment.this.default_domain}",
  )
}

# Dedicated least-privilege User-Assigned Managed Identities.
# Using UAMIs avoids the ACA chicken-and-egg race where an app tries to pull from ACR
# or read Key Vault before its RBAC assignment exists, and requires zero Entra App Registrations.
resource "azurerm_user_assigned_identity" "frontend" {
  name                = "id-${var.name_prefix}-frontend"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_user_assigned_identity" "backend" {
  name                = "id-${var.name_prefix}-backend"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# Least-privilege RBAC: frontend ONLY pulls images from ACR (no Key Vault or SQL access).
resource "azurerm_role_assignment" "frontend_acr_pull" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.frontend.principal_id
}

# Least-privilege RBAC: backend pulls images from ACR and reads secrets from Key Vault.
resource "azurerm_role_assignment" "backend_acr_pull" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
}

resource "azurerm_role_assignment" "backend_kv_secrets_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
}

resource "azurerm_container_app_environment" "this" {
  name                               = "cae-${var.name_prefix}"
  location                           = var.location
  resource_group_name                = var.resource_group_name
  logs_destination                   = var.log_analytics_workspace_id != null ? "log-analytics" : null
  log_analytics_workspace_id         = var.log_analytics_workspace_id
  infrastructure_subnet_id           = var.infrastructure_subnet_id
  infrastructure_resource_group_name = "rg-${var.name_prefix}-aca-infra"
  internal_load_balancer_enabled     = var.internal_load_balancer_enabled
  zone_redundancy_enabled            = var.zone_redundancy_enabled
  mutual_tls_enabled                 = var.mutual_tls_enabled
  tags                               = var.tags

  # Workload Profiles environment using the serverless Consumption profile:
  # supports Private Endpoint ACR pulls, VNet Service Endpoints, and scale-to-zero.
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  lifecycle {
    ignore_changes = [infrastructure_resource_group_name]
  }
}

# Internal-only backend API Container App (never exposed directly to the public internet).
resource "azurerm_container_app" "backend" {
  name                         = "ca-${var.name_prefix}-backend"
  container_app_environment_id = azurerm_container_app_environment.this.id
  resource_group_name          = var.resource_group_name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  registry {
    server   = var.acr_login_server
    identity = azurerm_user_assigned_identity.backend.id
  }

  # Prefer Key Vault secret reference via Managed Identity; fallback supports first-time bootstrap
  # against a strictly private Key Vault before secrets are seeded from inside the VNet.
  secret {
    name                = "oidc-access-token-check"
    key_vault_secret_id = local.use_kv_oidc_secret ? var.oidc_access_token_check_secret_id : null
    identity            = local.use_kv_oidc_secret ? azurerm_user_assigned_identity.backend.id : null
    value               = local.use_kv_oidc_secret ? null : var.oidc_access_token_check_fallback
  }

  dynamic "secret" {
    for_each = var.enable_application_insights ? [1] : []
    content {
      name  = "appinsights-connection-string"
      value = var.application_insights_connection_string
    }
  }

  ingress {
    external_enabled           = false
    allow_insecure_connections = false
    target_port                = 8080
    transport                  = "auto"

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }

  template {
    min_replicas = var.backend_min_replicas
    max_replicas = var.backend_max_replicas

    container {
      name   = "backend"
      image  = var.bootstrap_image
      cpu    = var.backend_cpu
      memory = var.backend_memory

      env {
        name  = "ASPNETCORE_HTTP_PORTS"
        value = "8080"
      }

      env {
        name  = "APP_PUBLIC_URL"
        value = local.frontend_public_url
      }

      env {
        name  = "API_UPSTREAM_SCHEME"
        value = "https"
      }

      env {
        name  = "API_UPSTREAM_HOST"
        value = azurerm_container_app.backend.ingress[0].fqdn
      }

      env {
        name  = "API_UPSTREAM_PORT"
        value = "443"
      }

      env {
        name  = "NGINX_RESOLVER"
        value = "auto"
      }

      env {
        name  = "OIDC_ISSUER"
        value = var.oidc_issuer
      }

      env {
        name  = "OIDC_CLIENT_ID"
        value = var.oidc_client_id
      }

      env {
        name  = "OIDC_AUDIENCE"
        value = var.oidc_audience
      }

      env {
        name  = "OIDC_SCOPES"
        value = var.oidc_scopes
      }

      dynamic "env" {
        for_each = trimspace(var.oidc_endpoint_origins) != "" ? [trimspace(var.oidc_endpoint_origins)] : []
        content {
          name  = "OIDC_ENDPOINT_ORIGINS"
          value = env.value
        }
      }

      env {
        name  = "OIDC_ISSUER"
        value = var.oidc_issuer
      }

      env {
        name  = "OIDC_CLIENT_ID"
        value = var.oidc_client_id
      }

      env {
        name  = "OIDC_AUDIENCE"
        value = var.oidc_audience
      }

      env {
        name        = "OIDC_ACCESS_TOKEN_CHECK"
        secret_name = "oidc-access-token-check"
      }

      # Ready-to-use passwordless Entra ID SQL connection coordinates (zero SQL passwords).
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.backend.client_id
      }

      dynamic "env" {
        for_each = var.enable_sql ? [1] : []
        content {
          name  = "AZURE_SQL_SERVER"
          value = var.sql_server_fqdn
        }
      }

      dynamic "env" {
        for_each = var.enable_sql ? [1] : []
        content {
          name  = "AZURE_SQL_DATABASE"
          value = var.sql_database_name
        }
      }

      dynamic "env" {
        for_each = var.enable_application_insights ? [1] : []
        content {
          name        = "APPLICATIONINSIGHTS_CONNECTION_STRING"
          secret_name = "appinsights-connection-string"
        }
      }

      dynamic "readiness_probe" {
        for_each = var.enable_http_probes ? [1] : []
        content {
          transport = "HTTP"
          port      = 8080
          path      = "/api/health"
        }
      }

      dynamic "liveness_probe" {
        for_each = var.enable_http_probes ? [1] : []
        content {
          transport               = "HTTP"
          port                    = 8080
          path                    = "/api/health"
          initial_delay           = 15
          interval_seconds        = 30
          failure_count_threshold = 3
        }
      }
    }

    http_scale_rule {
      name                = "http-concurrency"
      concurrent_requests = tostring(var.http_scale_concurrency)
    }
  }

  depends_on = [
    azurerm_role_assignment.backend_acr_pull,
    azurerm_role_assignment.backend_kv_secrets_user,
  ]

  # Decoupled App CD: GitHub Actions app-deploy workflow manages SHA-tagged images after initial bootstrap.
  lifecycle {
    ignore_changes = [
      template[0].container[0].image,
    ]
  }
}

# Frontend Nginx SPA Container App (proxies /api/ to the internal-only backend over HTTPS).
resource "azurerm_container_app" "frontend" {
  name                         = local.frontend_app_name
  container_app_environment_id = azurerm_container_app_environment.this.id
  resource_group_name          = var.resource_group_name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.frontend.id]
  }

  registry {
    server   = var.acr_login_server
    identity = azurerm_user_assigned_identity.frontend.id
  }

  ingress {
    # Managed external HTTPS ingress for the SPA frontend (backend remains internal-only).
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 8080
    transport                  = "auto"

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }

  template {
    min_replicas = var.frontend_min_replicas
    max_replicas = var.frontend_max_replicas

    container {
      name   = "frontend"
      image  = var.bootstrap_image
      cpu    = var.frontend_cpu
      memory = var.frontend_memory

      env {
        name  = "ASPNETCORE_HTTP_PORTS"
        value = "8080"
      }

      env {
        name  = "APP_PUBLIC_URL"
        value = local.frontend_public_url
      }

      env {
        name  = "API_UPSTREAM_SCHEME"
        value = "https"
      }

      env {
        name  = "API_UPSTREAM_HOST"
        value = azurerm_container_app.backend.ingress[0].fqdn
      }

      env {
        name  = "API_UPSTREAM_PORT"
        value = "443"
      }

      env {
        name  = "NGINX_RESOLVER"
        value = "auto"
      }

      env {
        name  = "OIDC_ISSUER"
        value = var.oidc_issuer
      }

      env {
        name  = "OIDC_CLIENT_ID"
        value = var.oidc_client_id
      }

      env {
        name  = "OIDC_AUDIENCE"
        value = var.oidc_audience
      }

      env {
        name  = "OIDC_SCOPES"
        value = var.oidc_scopes
      }

      dynamic "env" {
        for_each = trimspace(var.oidc_endpoint_origins) != "" ? [trimspace(var.oidc_endpoint_origins)] : []
        content {
          name  = "OIDC_ENDPOINT_ORIGINS"
          value = env.value
        }
      }

      dynamic "readiness_probe" {
        for_each = var.enable_http_probes ? [1] : []
        content {
          transport = "HTTP"
          port      = 8080
          path      = "/healthz"
        }
      }

      dynamic "liveness_probe" {
        for_each = var.enable_http_probes ? [1] : []
        content {
          transport               = "HTTP"
          port                    = 8080
          path                    = "/healthz"
          initial_delay           = 10
          interval_seconds        = 30
          failure_count_threshold = 3
        }
      }
    }

    http_scale_rule {
      name                = "http-concurrency"
      concurrent_requests = tostring(var.http_scale_concurrency)
    }
  }

  depends_on = [
    azurerm_role_assignment.frontend_acr_pull,
  ]

  lifecycle {
    ignore_changes = [
      template[0].container[0].image,
    ]
  }
}

# ==============================================================================
# Development Environment — Default Stack (~CA$7.30/mo, ~CA$88-$91/year in
# canadacentral; engineered to run live 24/7 for a full 12 months inside the
# ~CA$143/yr [US$100] Azure for Students credit cap)
# ==============================================================================
# Cost-survival guardrails built into this default stack:
# 1. VNet-integrated Container Apps (Consumption, min_replicas = 0, max_replicas = 1):
#    stays inside Azure Container Apps' monthly free grant (180k vCPU-s, 360k GiB-s,
#    2M requests/mo -> CA$0/yr for student demo traffic).
# 2. Free VNet Service Endpoints for Azure SQL and Key Vault (saves ~CA$33/mo on Private Endpoints).
# 3. ACR Basic (~CA$7.15/mo = ~CA$87/yr) secured with Entra ID RBAC (`admin_enabled = false`),
#    avoiding ACR Premium (~CA$72/mo).
# 4. Azure SQL Free Offer (GP_S_Gen5_2 Serverless, AutoPause on exhaustion -> CA$0/yr).
# 5. Log Analytics disabled by default (`enable_log_analytics = false` -> CA$0/yr; live console
#    logs remain available via `az containerapp logs show`). Toggle true if persistent logs are needed.
# 6. Passwordless Entra ID everywhere (User-Assigned Managed Identities; zero Entra App Registrations).
# 7. Budget module included but disabled by default (`enable_budget = false`) because Azure for Students
#    (MS-AZR-0170P) does not support Microsoft.Consumption budgets and enforces its ~CA$143 (US$100) limit natively.
#
# Compare side-by-side with `infra/environments/production/main.tf` to see the upgrades
# required when deploying on a customer's Pay-As-You-Go / Enterprise subscription.

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

locals {
  environment = "development"
  name_prefix = "${var.project_name}-dev"
  suffix      = random_string.suffix.result

  deployer_object_id  = coalesce(var.deployer_principal_id, data.azurerm_client_config.current.object_id)
  sql_admin_object_id = coalesce(var.entra_sql_admin_object_id, data.azurerm_client_config.current.object_id)
  sql_location        = coalesce(var.sql_location, var.location)
  sql_same_region     = local.sql_location == var.location

  tags = {
    project     = var.project_name
    environment = local.environment
    managed_by  = "opentofu"
    cost_tier   = "azure-for-students"
  }
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_prefix}-${local.suffix}"
  location = var.location
  tags     = local.tags
}

module "network" {
  source = "../../modules/network"

  name_prefix                = local.name_prefix
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  vnet_address_space         = "10.10.0.0/16"
  container_apps_subnet_cidr = "10.10.0.0/23"
  enable_service_endpoints   = true
  enable_private_endpoints   = false
  tags                       = local.tags
}

module "observability" {
  source = "../../modules/observability"

  enable_log_analytics        = var.enable_log_analytics
  name_prefix                 = "${local.name_prefix}-${local.suffix}"
  location                    = azurerm_resource_group.this.location
  resource_group_name         = azurerm_resource_group.this.name
  retention_in_days           = 30
  daily_quota_gb              = 0.023
  enable_application_insights = false
  tags                        = local.tags
}

module "key_vault" {
  source = "../../modules/key_vault"

  name                       = "kv-${substr(var.project_name, 0, 8)}-d-${local.suffix}"
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  enable_private_endpoint    = false
  allowed_subnet_ids         = [module.network.container_apps_subnet_id]
  allowed_ip_cidrs           = var.allowed_key_vault_ip_cidrs
  deployer_principal_id      = local.deployer_object_id
  initial_secrets = var.seed_key_vault_secrets ? {
    "oidc-access-token-check" = var.oidc_access_token_check
  } : {}
  enable_diagnostics = false
  tags               = local.tags
}

module "acr" {
  source = "../../modules/acr"

  name                    = "acr${var.project_name}dev${local.suffix}"
  location                = azurerm_resource_group.this.location
  resource_group_name     = azurerm_resource_group.this.name
  sku                     = "Basic"
  enable_private_endpoint = false
  deployer_principal_id   = local.deployer_object_id
  enable_diagnostics      = false
  tags                    = local.tags
}

module "sql" {
  count  = var.enable_sql ? 1 : 0
  source = "../../modules/sql"

  server_name                    = "sql-${local.name_prefix}-${local.suffix}"
  database_name                  = "${var.project_name}db"
  location                       = local.sql_location
  resource_group_name            = azurerm_resource_group.this.name
  tenant_id                      = data.azurerm_client_config.current.tenant_id
  entra_admin_login              = var.entra_sql_admin_login
  entra_admin_object_id          = local.sql_admin_object_id
  sku_name                       = var.sql_use_free_offer ? "GP_S_Gen5_2" : "Basic"
  max_size_gb                    = var.sql_use_free_offer ? 32 : 2
  storage_account_type           = "Local"
  zone_redundant                 = false
  free_limit_enabled             = var.sql_use_free_offer
  free_limit_exhaustion_behavior = "AutoPause"
  auto_pause_delay_in_minutes    = 60
  min_capacity                   = 0.5
  pitr_retention_days            = 7
  enable_long_term_retention     = false
  # Azure SQL VNet Service Endpoints require SQL Server and VNet subnet to share the same region.
  enable_service_endpoints = local.sql_same_region
  allowed_subnet_id        = local.sql_same_region ? module.network.container_apps_subnet_id : null
  enable_private_endpoint  = false
  enable_diagnostics       = false
  tags                     = local.tags
}

module "container_apps" {
  source = "../../modules/container_apps"

  name_prefix                    = "${local.name_prefix}-${local.suffix}"
  location                       = azurerm_resource_group.this.location
  resource_group_name            = azurerm_resource_group.this.name
  infrastructure_subnet_id       = module.network.container_apps_subnet_id
  log_analytics_workspace_id     = module.observability.log_analytics_workspace_id
  acr_id                         = module.acr.id
  acr_login_server               = module.acr.login_server
  key_vault_id                   = module.key_vault.id
  enable_sql                     = var.enable_sql
  sql_server_fqdn                = var.enable_sql ? module.sql[0].server_fqdn : null
  sql_database_name              = var.enable_sql ? module.sql[0].database_name : null
  internal_load_balancer_enabled = false
  zone_redundancy_enabled        = false
  mutual_tls_enabled             = true
  enable_http_probes             = var.enable_http_probes
  frontend_min_replicas          = 0
  frontend_max_replicas          = 1
  frontend_cpu                   = 0.25
  frontend_memory                = "0.5Gi"
  backend_min_replicas           = 0
  backend_max_replicas           = 1
  backend_cpu                    = 0.5
  backend_memory                 = "1Gi"
  app_public_url                 = var.app_public_url
  oidc_issuer                    = var.oidc_issuer
  oidc_client_id                 = var.oidc_client_id
  oidc_audience                  = var.oidc_audience
  oidc_scopes                    = var.oidc_scopes
  oidc_endpoint_origins          = var.oidc_endpoint_origins
  oidc_access_token_check_secret_id = (
    try(module.key_vault.secret_versionless_ids["oidc-access-token-check"], null) != null
    ? module.key_vault.secret_versionless_ids["oidc-access-token-check"]
    : var.oidc_access_token_check_secret_uri
  )
  oidc_access_token_check_fallback = var.oidc_access_token_check
  tags                             = local.tags
}

# Shared budget module — disabled by default on Azure for Students (MS-AZR-0170P rejects
# Microsoft.Consumption budgets). Enable if reusing this lean stack on a Pay-As-You-Go subscription.
module "budget" {
  source = "../../modules/budget"

  enabled             = var.enable_budget
  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.this.name
  resource_group_id   = azurerm_resource_group.this.id
  monthly_amount      = var.budget_monthly_amount
  contact_emails      = var.budget_contact_emails
  tags                = local.tags
}

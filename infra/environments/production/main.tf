# ==============================================================================
# Customer Production Environment (Pay-As-You-Go / Enterprise Agreement / CSP)
# ==============================================================================
# Reuses the exact same hardened modules as `infra/environments/development`, parameterized
# into two realistic client profiles under `profiles/` (CAD estimates for canadacentral):
#   1. profiles/small-shop.tfvars       (~CA$35-$65/mo)   - Lean PAYG baseline for smaller shops
#   2. profiles/security-premium.tfvars (~CA$185-$275/mo) - Default hardened Private Link & audit tier

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

locals {
  environment              = "production"
  name_prefix              = "${var.project_name}-prod"
  suffix                   = random_string.suffix.result
  enable_private_endpoints = var.network_isolation_mode == "private_endpoints"
  enable_service_endpoints = var.network_isolation_mode == "service_endpoints"

  deployer_object_id  = coalesce(var.deployer_principal_id, data.azurerm_client_config.current.object_id)
  sql_admin_object_id = coalesce(var.entra_sql_admin_object_id, data.azurerm_client_config.current.object_id)

  tags = {
    project      = var.project_name
    environment  = local.environment
    cost_profile = var.cost_profile
    managed_by   = "opentofu"
  }
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_prefix}-${local.suffix}"
  location = var.location
  tags     = local.tags
}

module "network" {
  source = "../../modules/network"

  name_prefix                   = local.name_prefix
  location                      = azurerm_resource_group.this.location
  resource_group_name           = azurerm_resource_group.this.name
  vnet_address_space            = "10.20.0.0/16"
  container_apps_subnet_cidr    = "10.20.0.0/23"
  private_endpoints_subnet_cidr = "10.20.4.0/24"
  enable_service_endpoints      = local.enable_service_endpoints
  enable_private_endpoints      = local.enable_private_endpoints
  tags                          = local.tags
}

module "observability" {
  source = "../../modules/observability"

  name_prefix                 = "${local.name_prefix}-${local.suffix}"
  location                    = azurerm_resource_group.this.location
  resource_group_name         = azurerm_resource_group.this.name
  retention_in_days           = var.log_retention_in_days
  daily_quota_gb              = var.log_daily_quota_gb
  enable_application_insights = var.enable_application_insights
  tags                        = local.tags
}

module "key_vault" {
  source = "../../modules/key_vault"

  name                        = "kv-${substr(var.project_name, 0, 8)}-p-${local.suffix}"
  location                    = azurerm_resource_group.this.location
  resource_group_name         = azurerm_resource_group.this.name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = "standard"
  soft_delete_retention_days  = 90
  purge_protection_enabled    = true
  enable_private_endpoint     = local.enable_private_endpoints
  allowed_subnet_ids          = local.enable_service_endpoints ? [module.network.container_apps_subnet_id] : []
  allowed_ip_cidrs            = local.enable_service_endpoints ? var.allowed_key_vault_ip_cidrs : []
  private_endpoints_subnet_id = module.network.private_endpoints_subnet_id
  private_dns_zone_id         = try(module.network.private_dns_zone_ids["key_vault"], null)
  deployer_principal_id       = local.deployer_object_id
  initial_secrets = var.seed_key_vault_secrets ? {
    "oidc-access-token-check" = var.oidc_access_token_check
  } : {}
  enable_diagnostics         = var.enable_diagnostics
  log_analytics_workspace_id = module.observability.log_analytics_workspace_id
  tags                       = local.tags
}

module "acr" {
  source = "../../modules/acr"

  name                        = "acr${var.project_name}prod${local.suffix}"
  location                    = azurerm_resource_group.this.location
  resource_group_name         = azurerm_resource_group.this.name
  sku                         = var.acr_sku
  enable_private_endpoint     = local.enable_private_endpoints
  private_endpoints_subnet_id = module.network.private_endpoints_subnet_id
  private_dns_zone_id         = try(module.network.private_dns_zone_ids["acr"], null)
  zone_redundancy_enabled     = var.acr_zone_redundancy_enabled
  retention_policy_in_days    = 30
  deployer_principal_id       = local.deployer_object_id
  enable_diagnostics          = var.enable_diagnostics
  log_analytics_workspace_id  = module.observability.log_analytics_workspace_id
  tags                        = local.tags
}

module "sql" {
  source = "../../modules/sql"

  server_name                 = "sql-${local.name_prefix}-${local.suffix}"
  database_name               = "${var.project_name}db"
  location                    = azurerm_resource_group.this.location
  resource_group_name         = azurerm_resource_group.this.name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  entra_admin_login           = var.entra_sql_admin_login
  entra_admin_object_id       = local.sql_admin_object_id
  sku_name                    = var.sql_sku_name
  max_size_gb                 = var.sql_max_size_gb
  storage_account_type        = var.sql_storage_account_type
  zone_redundant              = var.sql_zone_redundant
  free_limit_enabled          = false
  auto_pause_delay_in_minutes = var.sql_auto_pause_delay_in_minutes
  min_capacity                = 0.5
  pitr_retention_days         = var.sql_pitr_retention_days
  backup_interval_in_hours    = var.cost_profile == "security-premium" ? 12 : 24
  enable_long_term_retention  = var.sql_enable_long_term_retention
  ltr_weekly_retention        = "P4W"
  ltr_monthly_retention       = "P12M"
  ltr_yearly_retention        = var.cost_profile == "security-premium" ? "P5Y" : "P1Y"
  enable_service_endpoints    = local.enable_service_endpoints
  allowed_subnet_id           = module.network.container_apps_subnet_id
  enable_private_endpoint     = local.enable_private_endpoints
  private_endpoints_subnet_id = module.network.private_endpoints_subnet_id
  private_dns_zone_id         = try(module.network.private_dns_zone_ids["sql"], null)
  enable_diagnostics          = var.enable_diagnostics
  log_analytics_workspace_id  = module.observability.log_analytics_workspace_id
  tags                        = local.tags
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
  sql_server_fqdn                = module.sql.server_fqdn
  sql_database_name              = module.sql.database_name
  internal_load_balancer_enabled = false
  zone_redundancy_enabled        = var.aca_zone_redundancy_enabled
  mutual_tls_enabled             = true
  enable_http_probes             = var.enable_http_probes
  frontend_min_replicas          = var.frontend_min_replicas
  frontend_max_replicas          = var.frontend_max_replicas
  frontend_cpu                   = 0.25
  frontend_memory                = "0.5Gi"
  backend_min_replicas           = var.backend_min_replicas
  backend_max_replicas           = var.backend_max_replicas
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
  oidc_access_token_check_fallback       = var.oidc_access_token_check
  enable_application_insights            = var.enable_application_insights
  application_insights_connection_string = module.observability.application_insights_connection_string
  tags                                   = local.tags
}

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

# OPTIONAL: Scale-to-Zero VNet-Hosted GitHub Actions Runner (disabled by default).
# See docs/deployment/azure-opentofu.md for cost (~CA$0 idle) and private-ACR security benefits.
module "github_runner" {
  source = "../../modules/github_runner"

  enabled                        = var.enable_vnet_runner
  name_prefix                    = "${local.name_prefix}-${local.suffix}"
  location                       = azurerm_resource_group.this.location
  resource_group_name            = azurerm_resource_group.this.name
  container_app_environment_id   = module.container_apps.environment_id
  acr_id                         = module.acr.id
  acr_login_server               = module.acr.login_server
  key_vault_id                   = module.key_vault.id
  github_owner                   = var.github_owner
  github_repo                    = var.github_repo
  runner_label                   = var.vnet_runner_label
  runner_image                   = var.vnet_runner_image
  github_pat_key_vault_secret_id = var.github_pat_key_vault_secret_id
  tags                           = local.tags
}

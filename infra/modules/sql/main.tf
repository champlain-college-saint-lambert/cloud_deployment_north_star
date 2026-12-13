locals {
  is_serverless = startswith(var.sku_name, "GP_S_")
}

resource "azurerm_mssql_server" "this" {
  name                                 = var.server_name
  resource_group_name                  = var.resource_group_name
  location                             = var.location
  version                              = "12.0"
  minimum_tls_version                  = "1.2"
  public_network_access_enabled        = !var.enable_private_endpoint
  outbound_network_restriction_enabled = var.enable_private_endpoint

  # Passwordless Microsoft Entra ID-only authentication: zero SQL passwords exist or enter state.
  azuread_administrator {
    login_username              = var.entra_admin_login
    object_id                   = var.entra_admin_object_id
    tenant_id                   = var.tenant_id
    azuread_authentication_only = true
  }

  tags = var.tags
}

# Restrict access strictly to the Container Apps VNet subnet via free Service Endpoint (Development / Small Shop).
# Never opens the broad "Allow Azure Services (0.0.0.0)" firewall hole.
resource "azurerm_mssql_virtual_network_rule" "container_apps" {
  count     = var.enable_service_endpoints && !var.enable_private_endpoint ? 1 : 0
  name      = "vnet-rule-aca"
  server_id = azurerm_mssql_server.this.id
  subnet_id = var.allowed_subnet_id
}

# Zero-trust Private Endpoint + Private DNS Zone integration (Production Medium / Safest).
resource "azurerm_private_endpoint" "this" {
  count               = var.enable_private_endpoint ? 1 : 0
  name                = "pe-${var.server_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoints_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.server_name}"
    private_connection_resource_id = azurerm_mssql_server.this.id
    is_manual_connection           = false
    subresource_names              = ["sqlServer"]
  }

  private_dns_zone_group {
    name                 = "pdns-sql"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}

resource "azurerm_mssql_database" "this" {
  name                 = var.database_name
  server_id            = azurerm_mssql_server.this.id
  collation            = "SQL_Latin1_General_CP1_CI_AS"
  sku_name             = var.sku_name
  max_size_gb          = var.max_size_gb
  storage_account_type = var.storage_account_type
  zone_redundant       = var.zone_redundant

  # Azure SQL Free Offer (100,000 vCore-s + 32 GB/mo free, auto-pauses on exhaustion).
  free_limit_enabled             = var.free_limit_enabled ? true : null
  free_limit_exhaustion_behavior = var.free_limit_enabled ? var.free_limit_exhaustion_behavior : null

  # Serverless compute settings apply only to GP_S_* SKUs.
  auto_pause_delay_in_minutes = local.is_serverless ? var.auto_pause_delay_in_minutes : null
  min_capacity                = local.is_serverless ? var.min_capacity : null

  short_term_retention_policy {
    retention_days           = var.pitr_retention_days
    backup_interval_in_hours = var.backup_interval_in_hours
  }

  dynamic "long_term_retention_policy" {
    for_each = var.enable_long_term_retention ? [1] : []
    content {
      weekly_retention  = var.ltr_weekly_retention
      monthly_retention = var.ltr_monthly_retention
      yearly_retention  = var.ltr_yearly_retention
      week_of_year      = 1
    }
  }

  tags = var.tags

  lifecycle {
    precondition {
      condition     = !var.free_limit_enabled || local.is_serverless
      error_message = "Azure SQL free_limit_enabled requires a General Purpose Serverless SKU (e.g., GP_S_Gen5_2)."
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "database" {
  count                      = var.enable_diagnostics ? 1 : 0
  name                       = "diag-${var.database_name}"
  target_resource_id         = azurerm_mssql_database.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }

  enabled_log {
    category = "Errors"
  }

  enabled_log {
    category = "Deadlocks"
  }

  enabled_metric {
    category = "Basic"
  }
}

# Route Azure SQL Server audit records to Log Analytics (requires zero extra storage accounts).
resource "azurerm_mssql_server_extended_auditing_policy" "this" {
  count                  = var.enable_diagnostics ? 1 : 0
  server_id              = azurerm_mssql_server.this.id
  log_monitoring_enabled = true
}

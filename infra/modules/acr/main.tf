resource "azurerm_container_registry" "this" {
  name                          = var.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = var.sku
  admin_enabled                 = false
  anonymous_pull_enabled        = var.sku == "Basic" ? null : false
  public_network_access_enabled = !var.enable_private_endpoint
  network_rule_bypass_option    = "AzureServices"
  zone_redundancy_enabled       = var.sku == "Premium" ? var.zone_redundancy_enabled : false
  retention_policy_in_days      = var.sku == "Premium" ? var.retention_policy_in_days : null
  export_policy_enabled         = var.sku == "Premium" ? false : null
  tags                          = var.tags

  lifecycle {
    precondition {
      condition     = !var.enable_private_endpoint || var.sku == "Premium"
      error_message = "Azure Container Registry Private Endpoints strictly require the Premium SKU (~CA$72/month in canadacentral)."
    }
    precondition {
      condition     = !var.zone_redundancy_enabled || var.sku == "Premium"
      error_message = "Azure Container Registry zone redundancy strictly requires the Premium SKU."
    }
  }
}

resource "azurerm_private_endpoint" "this" {
  count               = var.enable_private_endpoint ? 1 : 0
  name                = "pe-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoints_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}"
    private_connection_resource_id = azurerm_container_registry.this.id
    is_manual_connection           = false
    subresource_names              = ["registry"]
  }

  private_dns_zone_group {
    name                 = "pdns-acr"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}

# Grant CI/CD deployer identity AcrPush (zero admin passwords).
resource "azurerm_role_assignment" "deployer_acr_push" {
  count                = var.deployer_principal_id != null ? 1 : 0
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = var.deployer_principal_id
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  count                      = var.enable_diagnostics ? 1 : 0
  name                       = "diag-${var.name}"
  target_resource_id         = azurerm_container_registry.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "ContainerRegistryRepositoryEvents"
  }

  enabled_log {
    category = "ContainerRegistryLoginEvents"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

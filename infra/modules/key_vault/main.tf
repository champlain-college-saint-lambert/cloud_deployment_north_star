resource "azurerm_key_vault" "this" {
  name                          = var.name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  tenant_id                     = var.tenant_id
  sku_name                      = var.sku_name
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = var.soft_delete_retention_days
  purge_protection_enabled      = var.purge_protection_enabled
  public_network_access_enabled = !var.enable_private_endpoint

  network_acls {
    bypass                     = "AzureServices"
    default_action             = "Deny"
    ip_rules                   = var.allowed_ip_cidrs
    virtual_network_subnet_ids = var.enable_private_endpoint ? [] : var.allowed_subnet_ids
  }

  tags = var.tags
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
    private_connection_resource_id = azurerm_key_vault.this.id
    is_manual_connection           = false
    subresource_names              = ["vault"]
  }

  private_dns_zone_group {
    name                 = "pdns-kv"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}

# Optional deployer RBAC grant for managing secrets when Key Vault data plane is reachable
# (e.g., running from a VNet runner or an explicitly allowlisted operator IP).
resource "azurerm_role_assignment" "deployer_secrets_officer" {
  count                = var.deployer_principal_id != null && nonsensitive(length(var.initial_secrets)) > 0 ? 1 : 0
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.deployer_principal_id
}

resource "azurerm_key_vault_secret" "initial" {
  for_each        = nonsensitive(toset(keys(var.initial_secrets)))
  name            = each.key
  value           = var.initial_secrets[each.key]
  key_vault_id    = azurerm_key_vault.this.id
  content_type    = "text/plain"
  expiration_date = var.secret_expiration_date
  tags            = var.tags

  depends_on = [
    azurerm_role_assignment.deployer_secrets_officer,
    azurerm_private_endpoint.this,
  ]
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  count                      = var.enable_diagnostics ? 1 : 0
  name                       = "diag-${var.name}"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AuditEvent"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

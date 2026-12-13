output "resource_group_name" {
  description = "Resource Group hosting the Production deployment."
  value       = azurerm_resource_group.this.name
}

output "cost_profile" {
  description = "Active client cost/resilience profile."
  value       = var.cost_profile
}

output "network_isolation_mode" {
  description = "Active PaaS isolation mode (private_endpoints or service_endpoints)."
  value       = var.network_isolation_mode
}

output "acr_name" {
  description = "Azure Container Registry name."
  value       = module.acr.name
}

output "acr_login_server" {
  description = "Azure Container Registry login server."
  value       = module.acr.login_server
}

output "frontend_app_name" {
  description = "Frontend Container App name."
  value       = module.container_apps.frontend_app_name
}

output "frontend_url" {
  description = "Frontend HTTPS URL."
  value       = module.container_apps.frontend_url
}

output "backend_app_name" {
  description = "Internal-only backend Container App name."
  value       = module.container_apps.backend_app_name
}

output "backend_internal_fqdn" {
  description = "Internal-only backend FQDN used as API_UPSTREAM_HOST during frontend image build."
  value       = module.container_apps.backend_internal_fqdn
}

output "key_vault_name" {
  description = "Key Vault name."
  value       = module.key_vault.name
}

output "key_vault_uri" {
  description = "Key Vault URI."
  value       = module.key_vault.vault_uri
}

output "sql_server_fqdn" {
  description = "Azure SQL Server FQDN (Entra ID authentication only)."
  value       = module.sql.server_fqdn
}

output "sql_database_name" {
  description = "Azure SQL Database name."
  value       = module.sql.database_name
}

output "backend_identity_name" {
  description = "Name of the backend User-Assigned Managed Identity."
  value       = module.container_apps.backend_identity_name
}

output "backend_identity_client_id" {
  description = "Client ID of the backend Managed Identity."
  value       = module.container_apps.backend_identity_client_id
}

output "vnet_runner_label" {
  description = "Self-hosted runner label for optional VNet Container Apps Job runner (null when disabled)."
  value       = module.github_runner.runner_label
}

output "budget_id" {
  description = "Consumption Budget ID monitoring this Production resource group."
  value       = module.budget.budget_id
}

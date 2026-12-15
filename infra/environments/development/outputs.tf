output "resource_group_name" {
  description = "Resource Group hosting the Development deployment."
  value       = azurerm_resource_group.this.name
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
  description = "Live HTTPS URL for the frontend SPA (register its /callback and / logout URLs in your OIDC provider)."
  value       = module.container_apps.frontend_url
}

output "backend_app_name" {
  description = "Internal backend Container App name."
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
  description = "Azure SQL Server FQDN (Entra ID authentication only; null when enable_sql = false)."
  value       = var.enable_sql ? module.sql[0].server_fqdn : null
}

output "sql_database_name" {
  description = "Azure SQL Database name (null when enable_sql = false)."
  value       = var.enable_sql ? module.sql[0].database_name : null
}

output "backend_identity_name" {
  description = "Name of the backend User-Assigned Managed Identity."
  value       = module.container_apps.backend_identity_name
}

output "backend_identity_client_id" {
  description = "Client ID of the backend Managed Identity (pass to scripts/grant-sql-mi-access.sh for Directory-Readers-free SQL grant)."
  value       = module.container_apps.backend_identity_client_id
}

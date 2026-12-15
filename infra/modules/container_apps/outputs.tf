output "environment_id" {
  description = "ID of the Azure Container Apps Environment."
  value       = azurerm_container_app_environment.this.id
}

output "environment_default_domain" {
  description = "Default domain of the Container Apps Environment."
  value       = azurerm_container_app_environment.this.default_domain
}

output "environment_static_ip_address" {
  description = "Static IP address of the Container Apps Environment."
  value       = azurerm_container_app_environment.this.static_ip_address
}

output "frontend_app_name" {
  description = "Name of the frontend Container App."
  value       = azurerm_container_app.frontend.name
}

output "frontend_fqdn" {
  description = "FQDN of the frontend Container App."
  value       = azurerm_container_app.frontend.ingress[0].fqdn
}

output "frontend_url" {
  description = "HTTPS origin URL of the frontend Container App (use as APP_PUBLIC_URL unless using a custom domain)."
  value       = "https://${azurerm_container_app.frontend.ingress[0].fqdn}"
}

output "backend_app_name" {
  description = "Name of the internal backend Container App."
  value       = azurerm_container_app.backend.name
}

output "backend_internal_fqdn" {
  description = "Internal-only FQDN of the backend Container App (injected as API_UPSTREAM_HOST on the frontend Container App at runtime)."
  value       = azurerm_container_app.backend.ingress[0].fqdn
}

output "frontend_identity_principal_id" {
  description = "Principal (Object) ID of the frontend User-Assigned Managed Identity."
  value       = azurerm_user_assigned_identity.frontend.principal_id
}

output "backend_identity_principal_id" {
  description = "Principal (Object) ID of the backend User-Assigned Managed Identity."
  value       = azurerm_user_assigned_identity.backend.principal_id
}

output "backend_identity_client_id" {
  description = "Client (Application) ID of the backend User-Assigned Managed Identity (used for SQL SID provisioning without Directory Readers)."
  value       = azurerm_user_assigned_identity.backend.client_id
}

output "backend_identity_name" {
  description = "Name of the backend User-Assigned Managed Identity."
  value       = azurerm_user_assigned_identity.backend.name
}

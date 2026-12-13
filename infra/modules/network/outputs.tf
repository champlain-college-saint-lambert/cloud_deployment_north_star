output "vnet_id" {
  description = "ID of the Virtual Network."
  value       = azurerm_virtual_network.this.id
}

output "vnet_name" {
  description = "Name of the Virtual Network."
  value       = azurerm_virtual_network.this.name
}

output "container_apps_subnet_id" {
  description = "ID of the delegated Container Apps subnet."
  value       = azurerm_subnet.container_apps.id
}

output "private_endpoints_subnet_id" {
  description = "ID of the Private Endpoints subnet, or null when Private Endpoints are disabled."
  value       = var.enable_private_endpoints ? azurerm_subnet.private_endpoints[0].id : null
}

output "private_dns_zone_ids" {
  description = "Map of service key (acr, key_vault, sql) to Private DNS Zone ID."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}

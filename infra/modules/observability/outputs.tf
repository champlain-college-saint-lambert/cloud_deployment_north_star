output "log_analytics_workspace_id" {
  description = "ID of the Log Analytics Workspace."
  value       = azurerm_log_analytics_workspace.this.id
}

output "log_analytics_workspace_name" {
  description = "Name of the Log Analytics Workspace."
  value       = azurerm_log_analytics_workspace.this.name
}

output "application_insights_id" {
  description = "ID of Application Insights, or null if disabled."
  value       = var.enable_application_insights ? azurerm_application_insights.this[0].id : null
}

output "application_insights_connection_string" {
  description = "Application Insights connection string, or null if disabled."
  value       = var.enable_application_insights ? azurerm_application_insights.this[0].connection_string : null
  sensitive   = true
}

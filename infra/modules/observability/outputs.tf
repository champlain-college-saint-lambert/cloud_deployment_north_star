output "log_analytics_workspace_id" {
  description = "ID of the Log Analytics Workspace, or null if disabled."
  value       = var.enable_log_analytics ? azurerm_log_analytics_workspace.this[0].id : null
}

output "log_analytics_workspace_name" {
  description = "Name of the Log Analytics Workspace, or null if disabled."
  value       = var.enable_log_analytics ? azurerm_log_analytics_workspace.this[0].name : null
}

output "application_insights_id" {
  description = "ID of Application Insights, or null if disabled."
  value       = var.enable_log_analytics && var.enable_application_insights ? azurerm_application_insights.this[0].id : null
}

output "application_insights_connection_string" {
  description = "Application Insights connection string, or null if disabled."
  value       = var.enable_log_analytics && var.enable_application_insights ? azurerm_application_insights.this[0].connection_string : null
  sensitive   = true
}

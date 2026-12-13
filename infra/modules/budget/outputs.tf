output "budget_id" {
  description = "Resource ID of the Consumption Budget, or null when disabled."
  value       = var.enabled ? azurerm_consumption_budget_resource_group.this[0].id : null
}

output "action_group_id" {
  description = "Resource ID of the Budget Action Group, or null when disabled."
  value       = var.enabled ? azurerm_monitor_action_group.this[0].id : null
}

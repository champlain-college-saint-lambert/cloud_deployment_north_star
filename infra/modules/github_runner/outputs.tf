output "job_id" {
  description = "Resource ID of the Container Apps Job GitHub runner, or null when disabled."
  value       = var.enabled ? azurerm_container_app_job.this[0].id : null
}

output "runner_identity_principal_id" {
  description = "Principal ID of the runner Managed Identity, or null when disabled."
  value       = var.enabled ? azurerm_user_assigned_identity.this[0].principal_id : null
}

output "runner_label" {
  description = "Runner label configured for workflow runs-on."
  value       = var.enabled ? var.runner_label : null
}

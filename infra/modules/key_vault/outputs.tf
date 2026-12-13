output "id" {
  description = "Resource ID of the Key Vault."
  value       = azurerm_key_vault.this.id
}

output "name" {
  description = "Name of the Key Vault."
  value       = azurerm_key_vault.this.name
}

output "vault_uri" {
  description = "HTTPS URI of the Key Vault."
  value       = azurerm_key_vault.this.vault_uri
}

output "secret_versionless_ids" {
  description = "Map of seeded secret names to their versionless Key Vault secret IDs (auto-tracks secret rotations)."
  value       = { for k, s in azurerm_key_vault_secret.initial : k => s.versionless_id }
}

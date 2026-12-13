# OpenTofu Native Client-Side State & Plan Encryption (AES-256-GCM wrapped by Azure Key Vault).
#
# Even if an attacker obtains raw Blob read access to the Azure Storage state container,
# both state files and saved plan artifacts remain cryptographically unreadable without
# Entra ID RBAC (`Key Vault Crypto User`) on the dedicated bootstrap Key Vault key.

terraform {
  encryption {
    key_provider "azure_vault" "state" {
      vault_uri      = var.state_encryption_key_vault_uri
      vault_key_name = var.state_encryption_key_name
      key_length     = 32
    }

    method "aes_gcm" "state" {
      keys = key_provider.azure_vault.state
    }

    state {
      method   = method.aes_gcm.state
      enforced = true
    }

    plan {
      method   = method.aes_gcm.state
      enforced = true
    }
  }
}

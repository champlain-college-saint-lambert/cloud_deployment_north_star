# OpenTofu Native Client-Side State & Plan Encryption (AES-256-GCM wrapped by Azure Key Vault).
#
# Production uses its own dedicated Key Vault key (`tofu-state-production`) completely isolated
# from Development/non-production state encryption keys.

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

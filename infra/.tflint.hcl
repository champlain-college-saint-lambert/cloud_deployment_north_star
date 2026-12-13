config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# `lifecycle { prevent_destroy = true }` only accepts a static literal in HCL, so enabling it
# in shared modules would break `development` teardown (`infra-destroy.yaml`). Production
# deletion safety is enforced via `prevent_deletion_if_contains_resources = true`, Key Vault
# purge protection, and GitHub Environment required reviewers.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}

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

# Disabled ONLY in this shared teaching repository because `lifecycle { prevent_destroy = true }`
# requires a static boolean literal in HCL and would block `development` teardown (`infra-destroy.yaml`).
#
# IMPORTANT FOR CUSTOMER PRODUCTION DEPLOYMENTS:
# When hosting real client production data, RE-ENABLE this rule (or use a separate production
# `.tflint.hcl` with `enabled = true`) and add `lifecycle { prevent_destroy = true }` on all
# stateful resources (`azurerm_key_vault`, `azurerm_mssql_server`, `azurerm_mssql_database`),
# alongside Azure `CanNotDelete` resource locks, Key Vault purge protection, and required reviewers.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}

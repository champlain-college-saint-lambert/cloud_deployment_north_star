# ==============================================================================
# Production Profile 1: SMALL SHOP (~CA$35-$65/month in canadacentral)
# ==============================================================================
# Target audience: Smaller local business / startup hosting a real commercial
# application on its own Pay-As-You-Go subscription while keeping monthly cloud
# bills predictable and lean.
#
# Cost & security balance (CAD estimates at ~1.43 CAD/USD):
# - Free VNet Service Endpoints for Azure SQL & Key Vault + ACR Basic (~CA$7/mo)
#   instead of ACR Premium + 3 Private Endpoints (saves ~CA$100/mo).
# - Container Apps scales to 0 when the shop is closed (~2-3s wake-up on first request;
#   set frontend_min_replicas / backend_min_replicas to 1 for ~CA$20-$35/mo if zero cold starts are preferred).
# - Azure SQL Standard S0 (~CA$22/mo flat, 7-day PITR backups, zero auto-pause cold start;
#   can lower to "Basic" 5 DTU at ~CA$7/mo for very light workloads).
# - Keeps passwordless Entra ID auth everywhere, Key Vault RBAC + purge protection,
#   Envoy mTLS, Application Insights, Log Analytics cap, and Budgets as Code.

cost_profile = "small-shop"

# Isolation: VNet Service Endpoints + Entra RBAC
network_isolation_mode      = "service_endpoints"
acr_sku                     = "Basic"
acr_zone_redundancy_enabled = false

# Azure SQL: Flat S0 (~CA$22/mo, 7-day PITR). Switch to "Basic" (max_size_gb = 2) for ~CA$7/mo.
sql_sku_name                   = "S0"
sql_max_size_gb                = 20
sql_storage_account_type       = "Local"
sql_zone_redundant             = false
sql_pitr_retention_days        = 7
sql_enable_long_term_retention = false

# Container Apps: Scale to zero on idle; set to 1 if zero cold starts are preferred
aca_zone_redundancy_enabled = false
frontend_min_replicas       = 0
frontend_max_replicas       = 3
backend_min_replicas        = 0
backend_max_replicas        = 3

# Observability & Budgets
log_retention_in_days       = 30
log_daily_quota_gb          = 1
enable_application_insights = true
enable_diagnostics          = false
enable_budget               = true
budget_monthly_amount       = 85 # CAD/month

# Uses standard GitHub-hosted ubuntu-latest runners
enable_vnet_runner = false

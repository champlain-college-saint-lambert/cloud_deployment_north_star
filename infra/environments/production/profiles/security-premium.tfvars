# ==============================================================================
# Production Profile 2: SECURITY PREMIUM (Default, ~CA$185-$275/mo in canadacentral)
# ==============================================================================
# Target audience: Security-conscious SMB / mid-market Canadian businesses
# (clinics, accounting/legal practices, B2B SaaS, regulated contractors) that
# need strict private networking, full audit trails, and long-term in-Canada
# backups without heavy enterprise infrastructure overhead.
#
# Key security upgrades over Small Shop (CAD estimates at ~1.43 CAD/USD):
# - Full Zero-Trust Private Networking: Private Endpoints + Private DNS Zones (~CA$33/mo)
#   for ACR Premium (~CA$72/mo, zone-redundant, export disabled), Key Vault, and Azure SQL
#   (`public_network_access_enabled = false` on all three).
# - Zone-Redundant Container Apps Environment (CA$0 extra platform fee) with `min_replicas = 1`
#   (eliminates cold starts; ~CA$20-$35/mo idle) and Envoy mTLS enabled.
# - Azure SQL Standard S1 (~CA$43/mo flat, 20 DTUs — or S0 ~CA$22/mo for lighter traffic) with
#   35-day PITR, 5-year Long-Term Retention (LTR), in-Canada Geo-Redundant backups (canadaeast),
#   12-hour differential backups, and SQL Security Auditing.
# - Full Audit/Diagnostic logging across ACR, Key Vault, and Azure SQL (90-day retention).
# - Optional scale-to-zero VNet GitHub Actions Runner (`enable_vnet_runner = true`, ~CA$0-$5/mo)
#   so CI/CD pushes container images directly to the Private ACR with zero public network exposure.

cost_profile = "security-premium"

# Isolation: Zero-Trust Private Link across ACR Premium, Key Vault, and Azure SQL
network_isolation_mode      = "private_endpoints"
acr_sku                     = "Premium"
acr_zone_redundancy_enabled = true

# Azure SQL: S1 (~CA$43/mo) + 35-day PITR + 5-yr LTR + in-Canada Geo-Redundant backups (canadaeast)
sql_sku_name                   = "S1"
sql_max_size_gb                = 50
sql_storage_account_type       = "Geo"
sql_zone_redundant             = false
sql_pitr_retention_days        = 35
sql_enable_long_term_retention = true

# Container Apps: Zone-redundant (CA$0 extra platform fee), 1 warm replica eliminates cold starts
aca_zone_redundancy_enabled = true
frontend_min_replicas       = 1
frontend_max_replicas       = 6
backend_min_replicas        = 1
backend_max_replicas        = 6

# Observability, Audit Diagnostics & Budgets
log_retention_in_days       = 90
log_daily_quota_gb          = 2
enable_application_insights = true
enable_diagnostics          = true
enable_budget               = true
budget_monthly_amount       = 325 # CAD/month

# Optional: Toggle true once you publish your ephemeral runner image & PAT secret in Key Vault
# so GitHub Actions pushes to Private ACR strictly inside the VNet (~CA$0 idle).
enable_vnet_runner = false

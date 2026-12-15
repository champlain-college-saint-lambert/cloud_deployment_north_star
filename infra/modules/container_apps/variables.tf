variable "name_prefix" {
  type        = string
  description = "Short prefix for Container Apps resources."
}

variable "location" {
  type        = string
  description = "Azure region."
  default     = "canadacentral"
}

variable "resource_group_name" {
  type        = string
  description = "Resource Group name."
}

variable "infrastructure_subnet_id" {
  type        = string
  description = "Delegated subnet ID for the Container Apps Environment."
}

variable "log_analytics_workspace_id" {
  type        = string
  description = "Optional Log Analytics Workspace ID (null disables persistent log storage for streaming-only logs)."
  default     = null
}

variable "acr_id" {
  type        = string
  description = "Resource ID of the Azure Container Registry."
}

variable "acr_login_server" {
  type        = string
  description = "Login server FQDN of the Azure Container Registry."
}

variable "key_vault_id" {
  type        = string
  description = "Resource ID of the Key Vault."
}

variable "enable_sql" {
  type        = bool
  description = "Inject AZURE_SQL_SERVER and AZURE_SQL_DATABASE into the backend Container App."
  default     = true
}

variable "sql_server_fqdn" {
  type        = string
  description = "Azure SQL Server FQDN exposed to the backend app."
  default     = null
}

variable "sql_database_name" {
  type        = string
  description = "Azure SQL Database name exposed to the backend app."
  default     = null
}

variable "internal_load_balancer_enabled" {
  type        = bool
  description = "Set true to restrict the Container Apps Environment load balancer to private VNet traffic only."
  default     = false
}

variable "zone_redundancy_enabled" {
  type        = bool
  description = "Enable availability zone redundancy across the Container Apps Environment."
  default     = false
}

variable "mutual_tls_enabled" {
  type        = bool
  description = "Enable Envoy-managed mTLS encryption between Container Apps inside the environment."
  default     = true
}

variable "bootstrap_image" {
  type        = string
  description = "Initial placeholder image used only on first tofu apply before app-deploy pushes SHA-tagged images to ACR."
  default     = "mcr.microsoft.com/dotnet/samples:aspnetapp"
}

variable "enable_http_probes" {
  type        = bool
  description = "Enable HTTP /healthz and /api/health probes (set true once real application images are deployed)."
  default     = false
}

variable "frontend_min_replicas" {
  type        = number
  description = "Minimum replicas for the frontend Container App (0 scales to zero for Development/Small Shop)."
  default     = 0
}

variable "frontend_max_replicas" {
  type        = number
  description = "Maximum replicas for the frontend Container App."
  default     = 3
}

variable "frontend_cpu" {
  type        = number
  description = "vCPU allocation per frontend replica."
  default     = 0.25
}

variable "frontend_memory" {
  type        = string
  description = "Memory allocation per frontend replica."
  default     = "0.5Gi"
}

variable "backend_min_replicas" {
  type        = number
  description = "Minimum replicas for the backend Container App (0 scales to zero; 1 eliminates cold starts)."
  default     = 0
}

variable "backend_max_replicas" {
  type        = number
  description = "Maximum replicas for the backend Container App."
  default     = 3
}

variable "backend_cpu" {
  type        = number
  description = "vCPU allocation per backend replica."
  default     = 0.5
}

variable "backend_memory" {
  type        = string
  description = "Memory allocation per backend replica."
  default     = "1Gi"
}

variable "http_scale_concurrency" {
  type        = number
  description = "Concurrent HTTP requests per replica before scaling out."
  default     = 50
}

variable "app_public_url" {
  type        = string
  description = "Optional custom HTTPS public origin for the frontend Container App (defaults to https://<frontend_app>.<environment_default_domain>)."
  default     = null
}

variable "oidc_issuer" {
  type        = string
  description = "Exact trusted HTTPS OIDC discovery issuer."
}

variable "oidc_client_id" {
  type        = string
  description = "Public SPA OIDC client identifier."
}

variable "oidc_audience" {
  type        = string
  description = "Expected API OIDC audience."
}

variable "oidc_scopes" {
  type        = string
  description = "Space-separated OIDC scopes requested by the SPA (must include openid)."
  default     = "openid profile email"
}

variable "oidc_endpoint_origins" {
  type        = string
  description = "Optional space-separated additional HTTPS origins allowed in the frontend Content-Security-Policy."
  default     = ""
}

variable "oidc_access_token_check_secret_id" {
  type        = string
  description = "Versionless Key Vault secret ID for OIDC_ACCESS_TOKEN_CHECK (preferred; null uses fallback during initial private KV bootstrap)."
  default     = null
}

variable "oidc_access_token_check_fallback" {
  type        = string
  description = "Fallback OIDC_ACCESS_TOKEN_CHECK value used only when oidc_access_token_check_secret_id is null."
  default     = "aud=https://api.example.invalid"
  sensitive   = true
}

variable "enable_application_insights" {
  type        = bool
  description = "Inject APPLICATIONINSIGHTS_CONNECTION_STRING into the backend Container App."
  default     = false
}

variable "application_insights_connection_string" {
  type        = string
  description = "Optional Application Insights connection string injected into the backend."
  default     = null
  sensitive   = true
}

variable "tags" {
  type        = map(string)
  description = "Common resource tags."
  default     = {}
}

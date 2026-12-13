# Budgets as Code (Resource Group scope + Azure Monitor Action Group).
# NOTE: Azure's Microsoft.Consumption API is unsupported on Azure for Students
# (offer MS-AZR-0170P) because Microsoft enforces its ~CA$140 (US$100) cap natively.
# Keep `enabled = false` in Development (Azure for Students) and `enabled = true` in Production.

resource "time_static" "budget_start" {
  count = var.enabled ? 1 : 0
}

resource "azurerm_monitor_action_group" "this" {
  count               = var.enabled ? 1 : 0
  name                = "ag-${var.name_prefix}-budget"
  resource_group_name = var.resource_group_name
  short_name          = substr(replace("bdg${var.name_prefix}", "/[^a-zA-Z0-9]/", ""), 0, 12)
  tags                = var.tags

  dynamic "email_receiver" {
    for_each = toset(var.contact_emails)
    content {
      name                    = "email-${index(var.contact_emails, email_receiver.value)}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_consumption_budget_resource_group" "this" {
  count             = var.enabled ? 1 : 0
  name              = "budget-${var.name_prefix}-monthly"
  resource_group_id = var.resource_group_id
  amount            = var.monthly_amount
  time_grain        = "Monthly"

  time_period {
    # Azure requires start_date to be the 1st of the month in UTC.
    start_date = coalesce(
      var.start_date,
      formatdate("YYYY-MM-01'T'00:00:00Z", time_static.budget_start[0].rfc3339),
    )
    end_date = var.end_date
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = var.contact_emails
    contact_groups = [azurerm_monitor_action_group.this[0].id]
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = var.contact_emails
    contact_groups = [azurerm_monitor_action_group.this[0].id]
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = var.contact_emails
    contact_groups = [azurerm_monitor_action_group.this[0].id]
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Forecasted"
    contact_emails = var.contact_emails
    contact_groups = [azurerm_monitor_action_group.this[0].id]
  }

  lifecycle {
    precondition {
      condition     = length(var.contact_emails) > 0
      error_message = "At least one email address in contact_emails is required when the budget module is enabled."
    }
  }
}

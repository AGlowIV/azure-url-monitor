resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
}

locals {
  suffix        = random_string.suffix.result
  storage_name  = substr(replace(lower("${var.name_prefix}${local.suffix}sa"), "-", ""), 0, 24)
  kv_name       = substr(replace(lower("${var.name_prefix}-${local.suffix}-kv"), "_", "-"), 0, 24)
  ai_name       = "${var.name_prefix}-${var.env}-${local.suffix}-ai"
  plan_name     = "${var.name_prefix}-${var.env}-${local.suffix}-plan"
  func_name     = substr("${var.name_prefix}-${var.env}-${local.suffix}-func", 0, 60)
}

resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
}

resource "azurerm_storage_account" "sa" {
  name                     = local.storage_name
  resource_group_name      = azurerm_resource_group.rg.name
  location                 = azurerm_resource_group.rg.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  allow_nested_items_to_be_public = false
}

resource "azurerm_application_insights" "ai" {
  name                = local.ai_name
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  application_type    = "web"
}

resource "azurerm_service_plan" "plan" {
  name                = local.plan_name
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  os_type             = "Linux"
  sku_name            = "Y1"
}

resource "azurerm_key_vault" "kv" {
  name                = local.kv_name
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  soft_delete_retention_days = 7
  purge_protection_enabled   = false

  enabled_for_template_deployment = true
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault_secret" "webhook" {
  name         = "alert-webhook-url"
  value        = var.alert_webhook_url
  key_vault_id = azurerm_key_vault.kv.id
}

resource "azurerm_linux_function_app" "func" {
  name                = local.func_name
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  service_plan_id     = azurerm_service_plan.plan.id

  storage_account_name       = azurerm_storage_account.sa.name
  storage_account_access_key = azurerm_storage_account.sa.primary_access_key

  identity {
    type = "SystemAssigned"
  }

  site_config {
    application_stack {
      python_version = "3.11"
    }
  }

  app_settings = {
    FUNCTIONS_EXTENSION_VERSION          = "~4"
    FUNCTIONS_WORKER_RUNTIME             = "python"
    ENV                                  = var.env
    URL_LIST                             = var.url_list
    LATENCY_THRESHOLD_MS                 = tostring(var.latency_threshold_ms)
    APPINSIGHTS_INSTRUMENTATIONKEY       = azurerm_application_insights.ai.instrumentation_key
    APPLICATIONINSIGHTS_CONNECTION_STRING = azurerm_application_insights.ai.connection_string

    // Key Vault reference (resolved at runtime)
    ALERT_WEBHOOK_URL = "@Microsoft.KeyVault(SecretUri=${azurerm_key_vault_secret.webhook.id})"
  }
}

// Allow Function MI to read secrets
resource "azurerm_key_vault_access_policy" "func_policy" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_linux_function_app.func.identity[0].principal_id

  secret_permissions = ["Get", "List"]
}

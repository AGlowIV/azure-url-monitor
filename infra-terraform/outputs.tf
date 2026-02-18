output "resource_group" {
  value = azurerm_resource_group.rg.name
}

output "function_app_name" {
  value = azurerm_linux_function_app.func.name
}

output "key_vault_name" {
  value = azurerm_key_vault.kv.name
}

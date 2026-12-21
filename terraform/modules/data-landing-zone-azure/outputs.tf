output "resource_group_name" {
  description = "Resource group of the data landing zone."
  value       = azurerm_resource_group.dlz.name
}

output "storage_account_name" {
  description = "ADLS Gen2 storage account name."
  value       = azurerm_storage_account.lake.name
}

output "storage_account_id" {
  description = "Resource ID of the lake storage account."
  value       = azurerm_storage_account.lake.id
}

output "dfs_endpoint" {
  description = "DFS endpoint host for abfss paths."
  value       = azurerm_storage_account.lake.primary_dfs_endpoint
}

output "container_urls" {
  description = "abfss URLs per lake container name."
  value = {
    for name in var.containers :
    name => "abfss://${name}@${azurerm_storage_account.lake.name}.dfs.core.windows.net/"
  }
}

output "key_vault_name" {
  description = "Key Vault name."
  value       = azurerm_key_vault.secrets.name
}

output "key_vault_uri" {
  description = "Key Vault URI for secret clients."
  value       = azurerm_key_vault.secrets.vault_uri
}

output "identity_id" {
  description = "Resource ID of the user-assigned managed identity."
  value       = azurerm_user_assigned_identity.dlz.id
}

output "identity_client_id" {
  description = "Client (application) ID of the user-assigned identity."
  value       = azurerm_user_assigned_identity.dlz.client_id
}

output "identity_principal_id" {
  description = "Object (principal) ID of the user-assigned identity."
  value       = azurerm_user_assigned_identity.dlz.principal_id
}

output "databricks_workspace_url" {
  description = "URL of the Databricks workspace control plane (null when enable_databricks is false)."
  value       = var.enable_databricks ? one(azurerm_databricks_workspace.dlz[*].workspace_url) : null
}

output "databricks_workspace_id" {
  description = "Resource ID of the Databricks workspace (null when enable_databricks is false)."
  value       = var.enable_databricks ? one(azurerm_databricks_workspace.dlz[*].id) : null
}

output "access_connector_id" {
  description = "Resource ID of the Databricks access connector (null when enable_databricks is false)."
  value       = var.enable_databricks ? one(azurerm_databricks_access_connector.lake[*].id) : null
}
# Reusable Azure data landing zone: ADLS Gen2 lake, RBAC Key Vault, user-assigned identity (docs/spec.md §14).

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

locals {
  tags = merge(
    {
      managed_by = "terraform"
      component  = "data-landing-zone"
    },
    var.tags,
  )

  # Globally unique suffix: name_prefix + environment + random_string (see NOTES.md).
  storage_account_name = substr("st${var.name_prefix}${var.environment}${random_string.suffix.result}", 0, 24)
  key_vault_name       = substr("kv${var.name_prefix}${var.environment}${random_string.suffix.result}", 0, 24)

  databricks_workspace_name              = "dbx-${var.name_prefix}-${var.environment}-dlz"
  databricks_managed_resource_group_name = "rg-${var.name_prefix}-${var.environment}-dbx-mrg"
  databricks_access_connector_name       = "ac-${var.name_prefix}-${var.environment}-dlz"

  # Not provisioned here (require the databricks provider / follow-on stack): Unity Catalog metastore,
  # storage credential, external locations, private endpoints, and diagnostic settings.
}

resource "azurerm_databricks_access_connector" "lake" {
  count = var.enable_databricks ? 1 : 0

  name                = local.databricks_access_connector_name
  resource_group_name = azurerm_resource_group.dlz.name
  location            = azurerm_resource_group.dlz.location
  tags                = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_role_assignment" "databricks_connector_storage" {
  count = var.enable_databricks ? 1 : 0

  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_databricks_access_connector.lake[0].identity[0].principal_id
}

resource "azurerm_databricks_workspace" "dlz" {
  count = var.enable_databricks ? 1 : 0

  name                        = local.databricks_workspace_name
  resource_group_name         = azurerm_resource_group.dlz.name
  location                    = azurerm_resource_group.dlz.location
  sku                         = "premium"
  managed_resource_group_name = local.databricks_managed_resource_group_name
  tags                        = local.tags

  custom_parameters {
    no_public_ip = true
  }
}

resource "azurerm_resource_group" "dlz" {
  name     = "rg-${var.name_prefix}-${var.environment}-dlz"
  location = var.location
  tags     = local.tags
}

resource "azurerm_storage_account" "lake" {
  name                            = local.storage_account_name
  resource_group_name             = azurerm_resource_group.dlz.name
  location                        = azurerm_resource_group.dlz.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  is_hns_enabled                  = true
  shared_access_key_enabled       = false
  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  tags                            = local.tags

  blob_properties {
    delete_retention_policy {
      days = 7
    }
  }
}

resource "azurerm_storage_container" "lake" {
  for_each = toset(var.containers)

  name                  = each.key
  storage_account_id    = azurerm_storage_account.lake.id
  container_access_type = "private"
}

resource "azurerm_key_vault" "secrets" {
  name                       = local.key_vault_name
  location                   = azurerm_resource_group.dlz.location
  resource_group_name        = azurerm_resource_group.dlz.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = var.key_vault_purge_protection
  tags                       = local.tags
}

resource "azurerm_user_assigned_identity" "dlz" {
  name                = "id-${var.name_prefix}-${var.environment}-dlz"
  location            = azurerm_resource_group.dlz.location
  resource_group_name = azurerm_resource_group.dlz.name
  tags                = local.tags
}

resource "azurerm_role_assignment" "identity_storage" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.dlz.principal_id
}

resource "azurerm_role_assignment" "identity_key_vault" {
  scope                = azurerm_key_vault.secrets.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.dlz.principal_id
}

resource "azurerm_role_assignment" "admin_key_vault_officer" {
  for_each = toset(var.admin_object_ids)

  scope                = azurerm_key_vault.secrets.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = each.value
}

resource "azurerm_role_assignment" "admin_storage_owner" {
  for_each = toset(var.admin_object_ids)

  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = each.value
}
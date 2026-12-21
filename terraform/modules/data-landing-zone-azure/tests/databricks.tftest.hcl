# Databricks workspace and access connector (docs/spec.md §14, Z2).

mock_provider "azurerm" {
  override_data {
    target = data.azurerm_client_config.current
    values = {
      tenant_id       = "11111111-1111-4111-8111-111111111111"
      subscription_id = "22222222-2222-4222-8222-222222222222"
      client_id       = "33333333-3333-4333-8333-333333333333"
      object_id       = "44444444-4444-4444-8444-444444444444"
    }
  }

  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz"
    }
  }

  mock_resource "azurerm_storage_account" {
    defaults = {
      id = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz/providers/Microsoft.Storage/storageAccounts/stdlzmock"
    }
  }

  mock_resource "azurerm_key_vault" {
    defaults = {
      id            = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz/providers/Microsoft.KeyVault/vaults/kvdlztest01devabcd"
      access_policy = []
    }
  }

  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-dlztest01-dev-dlz"
      principal_id = "55555555-5555-4555-8555-555555555555"
    }
  }

  mock_resource "azurerm_databricks_access_connector" {
    defaults = {
      id = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz/providers/Microsoft.Databricks/accessConnectors/ac-mock"
      identity = {
        principal_id = "66666666-6666-4666-8666-666666666666"
        type         = "SystemAssigned"
      }
    }
  }

  mock_resource "azurerm_databricks_workspace" {
    defaults = {
      id            = "/subscriptions/22222222-2222-4222-8222-222222222222/resourceGroups/rg-dlztest01-dev-dlz/providers/Microsoft.Databricks/workspaces/dbx-mock"
      workspace_url = "adb-1234567890123456.16.azuredatabricks.net"
    }
  }
}

variables {
  name_prefix = "dlztest01"
  environment = "dev"
}

run "databricks_defaults" {
  command = apply

  assert {
    condition     = length(azurerm_databricks_workspace.dlz) == 1
    error_message = "With enable_databricks true (default) the workspace must exist."
  }

  assert {
    condition     = azurerm_databricks_workspace.dlz[0].sku == "premium"
    error_message = "Workspace SKU must be premium for Unity Catalog."
  }

  assert {
    condition     = azurerm_databricks_workspace.dlz[0].custom_parameters[0].no_public_ip == true
    error_message = "Clusters must use secure cluster connectivity (no public IP)."
  }

  assert {
    condition = (
      azurerm_databricks_workspace.dlz[0].managed_resource_group_name ==
      "rg-dlztest01-dev-dbx-mrg"
    )
    error_message = "Managed resource group name must be set explicitly."
  }

  assert {
    condition     = length(azurerm_databricks_access_connector.lake) == 1
    error_message = "With enable_databricks true the access connector must exist."
  }

  assert {
    condition     = azurerm_databricks_access_connector.lake[0].identity[0].type == "SystemAssigned"
    error_message = "Access connector must use a system-assigned managed identity."
  }

  assert {
    condition = (
      azurerm_role_assignment.databricks_connector_storage[0].role_definition_name ==
      "Storage Blob Data Contributor" &&
      azurerm_role_assignment.databricks_connector_storage[0].scope ==
      azurerm_storage_account.lake.id &&
      azurerm_role_assignment.databricks_connector_storage[0].principal_id ==
      azurerm_databricks_access_connector.lake[0].identity[0].principal_id
    )
    error_message = "Connector identity must have Storage Blob Data Contributor on the lake."
  }
}

run "databricks_disabled" {
  command = plan

  variables {
    enable_databricks = false
  }

  assert {
    condition = (
      length(azurerm_databricks_workspace.dlz) == 0 &&
      length(azurerm_databricks_access_connector.lake) == 0 &&
      length(azurerm_role_assignment.databricks_connector_storage) == 0
    )
    error_message = "With enable_databricks false there must be no workspace, connector or connector role."
  }

  assert {
    condition = (
      output.databricks_workspace_url == null &&
      output.databricks_workspace_id == null &&
      output.access_connector_id == null
    )
    error_message = "Databricks outputs must be null when enable_databricks is false."
  }
}
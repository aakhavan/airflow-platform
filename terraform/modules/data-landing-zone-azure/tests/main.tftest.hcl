# Offline plan tests with a mocked Azure RM provider: no credentials, no API calls (docs/spec.md §14).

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

  # Apply validates Azure ID formats; random mock strings fail on role assignments and container scopes.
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

run "defaults" {
  command = plan

  assert {
    condition     = azurerm_storage_account.lake.is_hns_enabled == true
    error_message = "The lake must be ADLS Gen2 (HNS enabled)."
  }

  assert {
    condition = (
      azurerm_storage_account.lake.shared_access_key_enabled == false &&
      azurerm_storage_account.lake.allow_nested_items_to_be_public == false &&
      azurerm_storage_account.lake.min_tls_version == "TLS1_2" &&
      azurerm_storage_account.lake.https_traffic_only_enabled == true
    )
    error_message = "Storage must deny shared keys, block public nested items, require TLS 1.2 and HTTPS."
  }

  assert {
    condition     = azurerm_storage_account.lake.blob_properties[0].delete_retention_policy[0].days == 7
    error_message = "Blob soft delete must be 7 days."
  }

  assert {
    condition     = length(azurerm_storage_container.lake) == length(var.containers)
    error_message = "One container per containers entry."
  }

  assert {
    condition     = toset([for c in azurerm_storage_container.lake : c.name]) == toset(var.containers)
    error_message = "Container names must match the containers variable."
  }

  assert {
    condition     = azurerm_key_vault.secrets.rbac_authorization_enabled == true
    error_message = "Key Vault must use RBAC authorization."
  }

  assert {
    condition     = azurerm_key_vault.secrets.soft_delete_retention_days == 7
    error_message = "Key Vault soft delete must be 7 days."
  }

  assert {
    condition = (
      azurerm_role_assignment.identity_storage.role_definition_name == "Storage Blob Data Contributor" &&
      azurerm_role_assignment.identity_key_vault.role_definition_name == "Key Vault Secrets User"
    )
    error_message = "Identity roles must be Storage Blob Data Contributor and Key Vault Secrets User."
  }

  assert {
    condition     = azurerm_resource_group.dlz.name == "rg-dlztest01-dev-dlz"
    error_message = "Resource group name must follow rg-<prefix>-<env>-dlz."
  }

  assert {
    condition     = azurerm_user_assigned_identity.dlz.name == "id-dlztest01-dev-dlz"
    error_message = "Identity name must follow id-<prefix>-<env>-dlz."
  }

  assert {
    condition     = length(azurerm_role_assignment.admin_key_vault_officer) == 0 && length(azurerm_role_assignment.admin_storage_owner) == 0
    error_message = "With no admin_object_ids there must be no admin role assignments."
  }

  assert {
    condition = alltrue([
      for t in [
        azurerm_resource_group.dlz.tags,
        azurerm_storage_account.lake.tags,
        azurerm_key_vault.secrets.tags,
        azurerm_user_assigned_identity.dlz.tags,
      ] : t["managed_by"] == "terraform" && t["component"] == "data-landing-zone"
    ])
    error_message = "Resource group, storage account, key vault and identity must carry managed_by and component tags."
  }

  assert {
    condition     = azurerm_key_vault.secrets.purge_protection_enabled == var.key_vault_purge_protection
    error_message = "Purge protection must follow key_vault_purge_protection."
  }
}

run "purge_protection_on" {
  command = plan

  variables {
    key_vault_purge_protection = true
  }

  assert {
    condition     = azurerm_key_vault.secrets.purge_protection_enabled == true
    error_message = "Purge protection must be on when key_vault_purge_protection = true."
  }
}

run "rejects_short_container_name" {
  command = plan

  variables {
    containers = ["ab"]
  }

  expect_failures = [var.containers]
}

run "rejects_double_hyphen_container_name" {
  command = plan

  variables {
    containers = ["raw--curated"]
  }

  expect_failures = [var.containers]
}

run "custom_containers" {
  command = plan

  variables {
    containers = ["raw", "curated"]
  }

  assert {
    condition     = toset([for c in azurerm_storage_container.lake : c.name]) == toset(["raw", "curated"])
    error_message = "Containers must equal the variable list."
  }
}

run "apply_identity_rbac" {
  command = apply

  assert {
    condition     = length(azurerm_key_vault.secrets.access_policy) == 0
    error_message = "Key Vault must use RBAC only (no access_policy blocks)."
  }

  assert {
    condition = (
      azurerm_role_assignment.identity_storage.principal_id == azurerm_user_assigned_identity.dlz.principal_id &&
      azurerm_role_assignment.identity_storage.scope == azurerm_storage_account.lake.id
    )
    error_message = "identity_storage must use the dlz identity principal on the lake storage account."
  }

  assert {
    condition = (
      azurerm_role_assignment.identity_key_vault.principal_id == azurerm_user_assigned_identity.dlz.principal_id &&
      azurerm_role_assignment.identity_key_vault.scope == azurerm_key_vault.secrets.id
    )
    error_message = "identity_key_vault must use the dlz identity principal on the secrets vault."
  }
}

run "rejects_bad_name_prefix" {
  command = plan

  variables {
    name_prefix = "ab"
  }

  expect_failures = [var.name_prefix]
}
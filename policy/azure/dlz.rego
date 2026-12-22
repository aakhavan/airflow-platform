package main

import rego.v1

# Conftest hcl2 input: resource.<type>.<name> is a list of attribute objects;
# literals are JSON booleans/strings; expressions are "${...}" strings.

resources[type][name] := attrs if {
	some t, n
	attrs := input.resource[t][n][_]
	type := t
	name := n
}

storage_accounts[name] := attrs if {
	attrs := input.resource.azurerm_storage_account[name][_]
}

key_vaults[name] := attrs if {
	attrs := input.resource.azurerm_key_vault[name][_]
}

role_assignments[name] := attrs if {
	attrs := input.resource.azurerm_role_assignment[name][_]
}

databricks_workspaces[name] := attrs if {
	attrs := input.resource.azurerm_databricks_workspace[name][_]
}

taggable_types := {
	"azurerm_resource_group",
	"azurerm_storage_account",
	"azurerm_key_vault",
	"azurerm_user_assigned_identity",
	"azurerm_databricks_workspace",
	"azurerm_databricks_access_connector",
}

deny contains msg if {
	some name, attrs in storage_accounts
	not attrs.shared_access_key_enabled == false
	msg := sprintf("DLZ-001: storage account %s must set shared_access_key_enabled = false", [name])
}

deny contains msg if {
	some name, attrs in storage_accounts
	not attrs.is_hns_enabled == true
	msg := sprintf("DLZ-002: storage account %s must set is_hns_enabled = true", [name])
}

deny contains msg if {
	some name, attrs in storage_accounts
	not storage_tls_and_public_ok(attrs)
	msg := sprintf("DLZ-003: storage account %s must set min_tls_version = \"TLS1_2\" and allow_nested_items_to_be_public = false", [name])
}

storage_tls_and_public_ok(attrs) if {
	attrs.min_tls_version == "TLS1_2"
	attrs.allow_nested_items_to_be_public == false
}

deny contains msg if {
	some name, attrs in key_vaults
	not key_vault_rbac_ok(attrs)
	msg := sprintf("DLZ-004: key vault %s must use RBAC (rbac_authorization_enabled = true) and must not define access_policy blocks", [name])
}

key_vault_rbac_ok(attrs) if {
	attrs.rbac_authorization_enabled == true
	not "access_policy" in object.keys(attrs)
}

deny contains msg if {
	secrets := object.get(input.resource, "azurerm_key_vault_secret", {})
	count(object.keys(secrets)) > 0
	msg := "DLZ-005: Terraform must not declare azurerm_key_vault_secret resources (no secret values in state)"
}

deny contains msg if {
	some name, attrs in role_assignments
	literal_subscription_or_mgmt_scope(attrs.scope)
	msg := sprintf("DLZ-006: role assignment %s must not use a subscription or management-group scope literal", [name])
}

literal_subscription_or_mgmt_scope(scope) if {
	is_string(scope)
	startswith(scope, "/subscriptions/")
	not contains(scope, "/resourceGroups/")
}

literal_subscription_or_mgmt_scope(scope) if {
	is_string(scope)
	startswith(scope, "/providers/Microsoft.Management/")
}

deny contains msg if {
	some name, attrs in databricks_workspaces
	not attrs.sku == "premium"
	msg := sprintf("DLZ-007: Databricks workspace %s must set sku = \"premium\"", [name])
}

deny contains msg if {
	some t in taggable_types
	some name, attrs in resources[t]
	not "tags" in object.keys(attrs)
	msg := sprintf("DLZ-008: %s %s must declare a tags attribute", [t, name])
}
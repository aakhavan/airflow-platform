package main

import rego.v1

dlz_msgs(prefix, inp) := [m |
	some m in deny with input as inp
	startswith(m, prefix)
]

test_dlz001_bad if {
	count(dlz_msgs("DLZ-001:", bad_001_input)) > 0
}

test_dlz001_good if {
	count(dlz_msgs("DLZ-001:", good_storage_input)) == 0
}

test_dlz002_bad if {
	count(dlz_msgs("DLZ-002:", bad_002_input)) > 0
}

test_dlz002_good if {
	count(dlz_msgs("DLZ-002:", good_storage_input)) == 0
}

test_dlz003_bad if {
	count(dlz_msgs("DLZ-003:", bad_003_input)) > 0
}

test_dlz003_good if {
	count(dlz_msgs("DLZ-003:", good_storage_input)) == 0
}

test_dlz004_bad if {
	count(dlz_msgs("DLZ-004:", bad_004_input)) > 0
}

test_dlz004_good if {
	count(dlz_msgs("DLZ-004:", good_vault_input)) == 0
}

test_dlz005_bad if {
	count(dlz_msgs("DLZ-005:", bad_005_input)) > 0
}

test_dlz005_good if {
	count(dlz_msgs("DLZ-005:", good_vault_input)) == 0
}

test_dlz006_bad if {
	count(dlz_msgs("DLZ-006:", bad_006_input)) > 0
}

test_dlz006_good if {
	count(dlz_msgs("DLZ-006:", good_role_input)) == 0
}

test_dlz007_bad if {
	count(dlz_msgs("DLZ-007:", bad_007_input)) > 0
}

test_dlz007_good if {
	count(dlz_msgs("DLZ-007:", good_dbx_input)) == 0
}

test_dlz008_bad if {
	count(dlz_msgs("DLZ-008:", bad_008_input)) > 0
}

test_dlz008_good if {
	count(dlz_msgs("DLZ-008:", good_tagged_rg_input)) == 0
}

good_storage_input := {
	"resource": {"azurerm_storage_account": {"lake": [{
		"shared_access_key_enabled": false,
		"is_hns_enabled": true,
		"min_tls_version": "TLS1_2",
		"allow_nested_items_to_be_public": false,
		"tags": {},
	}]}},
}

bad_001_input := {
	"resource": {"azurerm_storage_account": {"bad": [{
		"shared_access_key_enabled": true,
		"is_hns_enabled": true,
		"min_tls_version": "TLS1_2",
		"allow_nested_items_to_be_public": false,
		"tags": {},
	}]}},
}

bad_002_input := {
	"resource": {"azurerm_storage_account": {"bad": [{
		"shared_access_key_enabled": false,
		"is_hns_enabled": false,
		"min_tls_version": "TLS1_2",
		"allow_nested_items_to_be_public": false,
		"tags": {},
	}]}},
}

bad_003_input := {
	"resource": {"azurerm_storage_account": {"bad": [{
		"shared_access_key_enabled": false,
		"is_hns_enabled": true,
		"min_tls_version": "TLS1_0",
		"allow_nested_items_to_be_public": true,
		"tags": {},
	}]}},
}

good_vault_input := {
	"resource": {"azurerm_key_vault": {"secrets": [{
		"rbac_authorization_enabled": true,
		"tags": {},
	}]}},
}

bad_004_input := {
	"resource": {"azurerm_key_vault": {"bad": [{
		"rbac_authorization_enabled": false,
		"access_policy": [{"object_id": "obj_id_for_tests_01"}],
		"tags": {},
	}]}},
}

bad_005_input := {
	"resource": {"azurerm_key_vault_secret": {"leak": [{"name": "demo", "value": "fake"}]}},
}

good_role_input := {
	"resource": {"azurerm_role_assignment": {"lake": [{
		"scope": "${azurerm_storage_account.lake.id}",
	}]}},
}

bad_006_input := {
	"resource": {"azurerm_role_assignment": {"bad": [{
		"scope": "/subscriptions/sub_id_for_tests_01",
	}]}},
}

good_dbx_input := {
	"resource": {"azurerm_databricks_workspace": {"dlz": [{
		"sku": "premium",
		"tags": "${local.tags}",
	}]}},
}

bad_007_input := {
	"resource": {"azurerm_databricks_workspace": {"bad": [{
		"sku": "standard",
		"tags": {},
	}]}},
}

good_tagged_rg_input := {
	"resource": {"azurerm_resource_group": {"dlz": [{
		"tags": "${local.tags}",
	}]}},
}

bad_008_input := {
	"resource": {"azurerm_resource_group": {"bare": [{
		"name": "rg-demo",
		"location": "westeurope",
	}]}},
}
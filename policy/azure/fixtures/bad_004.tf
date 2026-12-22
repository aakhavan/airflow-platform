resource "azurerm_key_vault" "bad" {
  name                       = "kvbad004test"
  location                   = "westeurope"
  resource_group_name        = "rg-test"
  tenant_id                  = "tenant_id_for_tests_01"
  sku_name                   = "standard"
  rbac_authorization_enabled = false

  access_policy {
    object_id = "obj_id_for_tests_01"
    secret_permissions = ["Get"]
  }

  tags = {}
}
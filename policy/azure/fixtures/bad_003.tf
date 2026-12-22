resource "azurerm_storage_account" "bad" {
  name                             = "stbad003test"
  resource_group_name              = "rg-test"
  location                         = "westeurope"
  account_tier                     = "Standard"
  account_replication_type         = "LRS"
  shared_access_key_enabled        = false
  is_hns_enabled                   = true
  min_tls_version                  = "TLS1_0"
  allow_nested_items_to_be_public  = true
  tags                             = {}
}
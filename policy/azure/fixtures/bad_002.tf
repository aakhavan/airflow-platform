resource "azurerm_storage_account" "bad" {
  name                             = "stbad002test"
  resource_group_name              = "rg-test"
  location                         = "westeurope"
  account_tier                     = "Standard"
  account_replication_type         = "LRS"
  shared_access_key_enabled        = false
  is_hns_enabled                   = false
  min_tls_version                  = "TLS1_2"
  allow_nested_items_to_be_public  = false
  tags                             = {}
}
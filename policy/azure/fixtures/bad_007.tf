resource "azurerm_databricks_workspace" "bad" {
  name                = "dbx-bad007-test"
  resource_group_name = "rg-test"
  location            = "westeurope"
  sku                 = "standard"
  tags                = {}
}
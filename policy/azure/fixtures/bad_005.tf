resource "azurerm_key_vault_secret" "leak" {
  name         = "demo-secret"
  value        = "not-a-real-secret"
  key_vault_id = "kv_id_for_tests_01"
}
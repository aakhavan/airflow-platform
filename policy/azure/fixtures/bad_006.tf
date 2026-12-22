resource "azurerm_role_assignment" "bad" {
  scope                = "/subscriptions/sub_id_for_tests_01"
  role_definition_name = "Reader"
  principal_id         = "principal_id_for_tests_01"
}
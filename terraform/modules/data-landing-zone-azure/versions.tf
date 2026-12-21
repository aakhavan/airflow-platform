terraform {
  # Pinned to the Terraform minor used by the acceptance (stack/versions.yaml); 1.7+ is needed for mock_provider.
  required_version = "~> 1.13.0"

  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # 4.x aligns RBAC-first Key Vault and Entra-only storage with spec §14; validate against the locked minor.
      version = "~> 4.81"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}
# Azure data landing zone environment. Local state by default; scripts/remote-state.ps1 (S9) writes
# backend.tf when used. Credentials come from your own Azure CLI login; this root never stores secrets.

terraform {
  required_version = "~> 1.13.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id     = var.subscription_id
  storage_use_azuread = true
}

module "data_landing_zone" {
  source = "../../modules/data-landing-zone-azure"

  name_prefix                = var.name_prefix
  environment                = var.environment
  location                   = var.location
  tags                       = var.tags
  containers                 = var.containers
  admin_object_ids           = var.admin_object_ids
  enable_databricks          = var.enable_databricks
  key_vault_purge_protection = var.key_vault_purge_protection
}
variable "name_prefix" {
  description = "Short lowercase prefix for resource names (3–10 letters or digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.name_prefix))
    error_message = "name_prefix must be 3–10 lowercase letters or digits."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be dev, test, or prod."
  }
}

variable "location" {
  description = "Azure region for the landing zone."
  type        = string
  default     = "germanywestcentral"
}

variable "tags" {
  description = "Extra tags merged onto every taggable resource."
  type        = map(string)
  default     = {}
}

variable "containers" {
  description = "ADLS Gen2 container names created on the lake storage account."
  type        = list(string)
  default     = ["bronze", "silver", "gold"]

  validation {
    condition     = length(var.containers) > 0
    error_message = "containers must include at least one name."
  }

  validation {
    condition = alltrue([
      for name in var.containers : can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", name)) && !strcontains(name, "--")
    ])
    error_message = "Each container name must be 3-63 chars of lowercase letters, digits and single hyphens, starting and ending with a letter or digit (Azure container rules)."
  }
}

variable "admin_object_ids" {
  description = "Entra object IDs that receive Key Vault Secrets Officer and Storage Blob Data Owner on this zone."
  type        = list(string)
  default     = []
}

variable "enable_databricks" {
  description = "When true, Z2 provisions a Databricks workspace and access connector (not used in Z1)."
  type        = bool
  default     = true
}

variable "key_vault_purge_protection" {
  description = "Enable purge protection on the Key Vault (true for prod; false allows dev destroy/recreate)."
  type        = bool
  default     = false
}
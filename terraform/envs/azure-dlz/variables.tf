variable "subscription_id" {
  description = "Azure subscription ID for this deployment."
  type        = string
}

variable "name_prefix" {
  description = "Short lowercase prefix for resource names (see the module)."
  type        = string
  default     = "datalz01"
}

variable "environment" {
  description = "Deployment environment (dev, test, prod)."
  type        = string
  default     = "dev"
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "germanywestcentral"
}

variable "tags" {
  description = "Extra tags merged onto the landing zone."
  type        = map(string)
  default     = {}
}

variable "containers" {
  description = "Lake container names."
  type        = list(string)
  default     = ["bronze", "silver", "gold"]
}

variable "admin_object_ids" {
  description = "Entra object IDs for break-glass admin on the vault and lake."
  type        = list(string)
  default     = []
}

variable "enable_databricks" {
  description = "Reserved for Z2; keep true unless you want a lake-only stack."
  type        = bool
  default     = true
}

variable "key_vault_purge_protection" {
  description = "Enable Key Vault purge protection (recommended for prod)."
  type        = bool
  default     = false
}
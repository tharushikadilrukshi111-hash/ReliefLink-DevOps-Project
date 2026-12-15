variable "subscription_id" {
  description = "Authorized Azure subscription ID"
  type        = string
}

variable "resource_group_name" {
  description = "Existing authorized Azure resource group"
  type        = string
}

variable "project_name" {
  description = "Prefix for newly managed infrastructure"
  type        = string
  default     = "relieflink-devops"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,23}$", var.project_name))
    error_message = "Project name must contain 3 to 24 lowercase letters, numbers or hyphens."
  }
}

variable "vm_size" {
  description = "Approved Azure VM size"
  type        = string
  default     = "Standard_B2als_v2"
}

variable "admin_username" {
  description = "Linux VM administrator username"
  type        = string
  default     = "reliefadmin"
}

variable "ssh_public_key" {
  description = "Authorized SSH public key"
  type        = string
}

variable "ssh_source_cidr" {
  description = "Approved administrator public IPv4 address in CIDR format"
  type        = string

  validation {
    condition = (
      can(cidrnetmask(var.ssh_source_cidr)) &&
      endswith(var.ssh_source_cidr, "/32")
    )

    error_message = "Use an approved single IPv4 address with a /32 prefix."
  }
}

variable "vnet_address_space" {
  description = "Approved virtual network address range"
  type        = string
  default     = "10.80.0.0/16"
}

variable "subnet_address_prefix" {
  description = "Approved application subnet address range"
  type        = string
  default     = "10.80.1.0/24"
}

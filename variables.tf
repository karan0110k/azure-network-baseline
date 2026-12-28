variable "project" {
  description = "Short lowercase prefix for resource names."
  type        = string
  default     = "atlas"
  nullable    = false
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,14}$", var.project))
    error_message = "Use 2–15 lowercase letters or digits, starting with a letter."
  }
}

variable "environment" {
  description = "Environment name. Use a separate state per environment."
  type        = string
  nullable    = false
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "Select dev, stage or prod."
  }
}

variable "location" {
  description = "Azure region for the resource group and network."
  type        = string
  default     = "centralindia"
  nullable    = false
}

variable "network_cidr" {
  description = "Aligned RFC 1918 IPv4 /16. Choose a range that does not overlap connected networks."
  type        = string
  nullable    = false
  validation {
    condition = try(
      endswith(var.network_cidr, "/16") &&
      cidrhost(var.network_cidr, 0) == split("/", var.network_cidr)[0] &&
      can(regex("^(10[.]|172[.](1[6-9]|2[0-9]|3[01])[.]|192[.]168[.])", var.network_cidr)),
      false
    )
    error_message = "Supply a private IPv4 network on a /16 boundary, for example 10.42.0.0/16."
  }
}

variable "reader_group_id" {
  description = "Optional Entra group object ID for resource-group Reader access."
  type        = string
  default     = null
  validation {
    condition     = var.reader_group_id == null || can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.reader_group_id))
    error_message = "Supply a group object UUID or leave the value null."
  }
}

variable "location" {
  description = "Azure region. The Azure for Students subscription only allows: malaysiawest, eastasia, koreacentral, uaenorth, southafricanorth."
  type        = string
  default     = "eastasia"

  validation {
    condition     = contains(["malaysiawest", "eastasia", "koreacentral", "uaenorth", "southafricanorth"], var.location)
    error_message = "The student subscription policy only allows malaysiawest, eastasia, koreacentral, uaenorth or southafricanorth."
  }
}

variable "prefix" {
  description = "Name prefix for every resource."
  type        = string
  default     = "queueless"
}

variable "dns_name_label" {
  description = "Public DNS label. The app is served at http://<label>.<location>.cloudapp.azure.com. Must be unique in the region."
  type        = string
  default     = "queueless-app"
}

variable "vm_size" {
  description = "VM size. Standard_B2ats_v2 (2 vCPU, 1 GiB) is in the free services and is offered to this subscription in eastasia."
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "admin_username" {
  description = "Linux admin user that Ansible logs in as."
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key_paths" {
  description = "Public SSH keys allowed to log in as the admin user. keys/queueless_azure.pub is the laptop key (~/.ssh/queueless_azure); keys/queueless_azure_lab.pub is the lab PC key (~/.ssh/queueless_azure_lab), whose private half is the Jenkins credential queueless-azure-ssh-key that Ansible uses."
  type        = list(string)
  default     = ["keys/queueless_azure.pub", "keys/queueless_azure_lab.pub"]
}

variable "admin_cidrs" {
  description = "CIDRs allowed to reach SSH (port 22). Jenkins passes the lab PC's public IP, e.g. [\"203.0.113.10/32\"]."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0 && alltrue([for c in var.admin_cidrs : can(cidrhost(c, 0)) && c != "0.0.0.0/0"])
    error_message = "Give at least one real CIDR such as \"203.0.113.10/32\". Opening SSH to 0.0.0.0/0 is not allowed."
  }
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default = {
    project    = "queueless"
    managed_by = "terraform"
  }
}

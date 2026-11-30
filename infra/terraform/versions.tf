terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  # Remote state in an Azure Storage account, so every Jenkins build sees the
  # same state. The storage account itself is created once by hand (see
  # docs/azure-setup.md) and its names are passed at init time:
  #   terraform init -backend-config=backend.hcl
  backend "azurerm" {}
}

provider "azurerm" {
  features {}

  # Jenkins logs in with a service principal through the ARM_CLIENT_ID,
  # ARM_CLIENT_SECRET, ARM_TENANT_ID and ARM_SUBSCRIPTION_ID environment
  # variables. On a laptop, `az login` is enough.
  # Microsoft.Compute, Microsoft.Network and Microsoft.Storage are registered
  # once by hand (docs/azure-setup.md), so Terraform does not try to register
  # every Azure provider on each run.
  resource_provider_registrations = "none"
}

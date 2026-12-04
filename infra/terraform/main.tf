# QueueLess on an Azure VM.
#
#   Terraform (this folder)  creates the infrastructure: network, firewall,
#                            public IP and an Ubuntu VM.
#   Ansible (infra/ansible)  configures the VM: Docker, docker-compose.prod.yml,
#                            secrets, and the Docker Hub images.
#
# Sized to stay inside the Azure free services that Azure for Students includes
# (750 h/month of a small B-series Linux VM, 2 x 64 GiB P6 managed disks,
# Standard public IPv4 hours). One VM running all month is about 744 h.

locals {
  fqdn    = "${var.dns_name_label}.${var.location}.cloudapp.azure.com"
  app_url = "http://${local.fqdn}"
}

resource "azurerm_resource_group" "main" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = var.tags
}

# --- Network -----------------------------------------------------------------

resource "azurerm_virtual_network" "main" {
  name                = "${var.prefix}-vnet"
  address_space       = ["10.10.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = var.tags
}

resource "azurerm_subnet" "app" {
  name                 = "${var.prefix}-app-subnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.10.1.0/24"]
}

# Firewall: SSH only from the admin IPs (the lab PC that runs Jenkins/Ansible),
# HTTP open to everyone. The API (5000) and PostgreSQL (5432) stay on the
# Docker internal network on the VM and are never opened here.
resource "azurerm_network_security_group" "app" {
  name                = "${var.prefix}-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = var.tags

  security_rule {
    name                       = "allow-ssh-from-admin"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefixes    = var.admin_cidrs
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "allow-http"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_public_ip" "app" {
  name                = "${var.prefix}-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.dns_name_label
  tags                = var.tags
}

resource "azurerm_network_interface" "app" {
  name                = "${var.prefix}-nic"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = var.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.app.id
  }
}

# --- Virtual machine ---------------------------------------------------------
# A bare Ubuntu server with SSH-key login only. Everything on it is installed
# by Ansible, not here.

resource "azurerm_linux_virtual_machine" "app" {
  name                            = "${var.prefix}-vm"
  computer_name                   = "${var.prefix}-vm"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  size                            = var.vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app.id]
  tags                            = var.tags

  # One block per trusted key: the laptop key and the lab PC key (the one in
  # the Jenkins credential queueless-azure-ssh-key).
  dynamic "admin_ssh_key" {
    for_each = var.ssh_public_key_paths
    content {
      username   = var.admin_username
      public_key = file(admin_ssh_key.value)
    }
  }

  # 64 GiB Premium SSD = a P6 disk, which the free services cover.
  os_disk {
    name                 = "${var.prefix}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
    disk_size_gb         = 64
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

output "public_ip" {
  description = "Public IP of the VM. Ansible connects to it over SSH."
  value       = azurerm_public_ip.app.ip_address
}

output "admin_username" {
  description = "User Ansible logs in as."
  value       = var.admin_username
}

output "app_url" {
  description = "Public URL of QueueLess (also the CORS origin)."
  value       = local.app_url
}

output "health_url" {
  description = "API health check through nginx."
  value       = "${local.app_url}/api/health"
}

output "ssh_command" {
  description = "How to log in by hand."
  value       = "ssh -i ~/.ssh/queueless_azure ${var.admin_username}@${azurerm_public_ip.app.ip_address}"
}

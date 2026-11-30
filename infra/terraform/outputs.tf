output "app_url" {
  description = "Public URL of QueueLess."
  value       = local.app_url
}

output "health_url" {
  description = "API health check through nginx."
  value       = "${local.app_url}/api/health"
}

output "public_ip" {
  description = "Public IP of the container group (changes when the group is recreated; the DNS name does not)."
  value       = azurerm_container_group.app.ip_address
}

output "deployed_images" {
  description = "Images that are running."
  value = {
    backend  = "${var.dockerhub_user}/queueless-backend:${var.image_tag}"
    frontend = "${var.dockerhub_user}/queueless-frontend:${var.image_tag}"
  }
}

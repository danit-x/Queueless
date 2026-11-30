# QueueLess on Azure Container Instances (ACI).
#
#   Docker Hub images  ->  Terraform  ->  one ACI container group
#
# The group runs the same three containers as docker-compose.prod.yml:
#   frontend (nginx, public port 80)  ->  backend (Node API, :5000)  ->  db (PostgreSQL, :5432)
#
# Containers in one ACI group share a network namespace, so they reach each
# other on 127.0.0.1 instead of Compose service names. Only port 80 is public.
#
# The database has no persistent volume (Azure Files does not support the
# file ownership PostgreSQL needs). Data is lost whenever the group is
# recreated, e.g. on every deploy of a new image tag. Fine for a demo; a real
# deployment would use Azure Database for PostgreSQL instead.

locals {
  fqdn          = "${var.dns_name_label}.${var.location}.azurecontainer.io"
  app_url       = "http://${local.fqdn}"
  db_name       = "queueless"
  db_user       = "postgres"
  use_hub_login = var.dockerhub_token != ""
}

resource "azurerm_resource_group" "main" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = var.tags
}

resource "azurerm_container_group" "app" {
  name                = "${var.prefix}-aci"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = var.dns_name_label
  restart_policy      = "Always"
  tags                = var.tags

  exposed_port {
    port     = 80
    protocol = "TCP"
  }

  dynamic "image_registry_credential" {
    for_each = local.use_hub_login ? [1] : []
    content {
      server   = "index.docker.io"
      username = var.dockerhub_user
      password = var.dockerhub_token
    }
  }

  # --- PostgreSQL ------------------------------------------------------------
  container {
    name   = "db"
    image  = "postgres:16-alpine"
    cpu    = 0.5
    memory = 1

    environment_variables = {
      POSTGRES_USER = local.db_user
      POSTGRES_DB   = local.db_name
    }

    secure_environment_variables = {
      POSTGRES_PASSWORD = var.postgres_password
    }

    # schema.sql runs once, when the empty database is first initialised,
    # the same way docker-compose.prod.yml mounts it.
    volume {
      name       = "db-init"
      mount_path = "/docker-entrypoint-initdb.d"
      read_only  = true
      secret = {
        "01-schema.sql" = filebase64("${path.module}/../../database/schema.sql")
      }
    }
  }

  # --- Backend API -----------------------------------------------------------
  container {
    name   = "backend"
    image  = "${var.dockerhub_user}/queueless-backend:${var.image_tag}"
    cpu    = 0.5
    memory = 0.5

    environment_variables = {
      NODE_ENV      = "production"
      PORT          = "5000"
      DATABASE_SSL  = "off"
      CLIENT_ORIGIN = local.app_url
      AUTO_MIGRATE  = "false"
      TRUST_PROXY   = "true"
    }

    secure_environment_variables = {
      DATABASE_URL = "postgresql://${local.db_user}:${urlencode(var.postgres_password)}@127.0.0.1:5432/${local.db_name}"
      JWT_SECRET   = var.jwt_secret
    }

    # Until the database is ready the API exits and ACI restarts it
    # (restart_policy = Always). These probes keep traffic away until then.
    readiness_probe {
      http_get {
        path   = "/api/health"
        port   = 5000
        scheme = "http"
      }
      initial_delay_seconds = 20
      period_seconds        = 10
      failure_threshold     = 6
    }
  }

  # --- Frontend (nginx) ------------------------------------------------------
  container {
    name   = "frontend"
    image  = "${var.dockerhub_user}/queueless-frontend:${var.image_tag}"
    cpu    = 0.25
    memory = 0.5

    ports {
      port     = 80
      protocol = "TCP"
    }

    # The image proxies /api to http://backend:5000 (a Compose service name).
    # ACI has no service names, so point nginx at 127.0.0.1 before it starts.
    commands = [
      "/bin/sh", "-c",
      "sed -i 's#http://backend:5000#http://127.0.0.1:5000#' /etc/nginx/conf.d/default.conf && exec nginx -g 'daemon off;'",
    ]

    liveness_probe {
      http_get {
        path   = "/healthz"
        port   = 80
        scheme = "http"
      }
      initial_delay_seconds = 10
      period_seconds        = 30
    }
  }
}

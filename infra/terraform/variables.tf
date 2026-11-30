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
  description = "Public DNS label. The app is served at http://<label>.<location>.azurecontainer.io. Must be unique in the region."
  type        = string
  default     = "queueless-app"
}

# --- Images (pushed to Docker Hub by the CI pipeline) ------------------------

variable "dockerhub_user" {
  description = "Docker Hub account that holds the images."
  type        = string
  default     = "danit778"
}

variable "image_tag" {
  description = "Image tag to deploy, e.g. latest or jenkins-3-e4b86c8."
  type        = string
  default     = "latest"
}

variable "dockerhub_token" {
  description = "Optional Docker Hub access token. The images are public; a token only avoids anonymous pull rate limits."
  type        = string
  default     = ""
  sensitive   = true
}

# --- App secrets (from Jenkins credentials as TF_VAR_...) --------------------

variable "postgres_password" {
  description = "PostgreSQL password."
  type        = string
  sensitive   = true
}

variable "jwt_secret" {
  description = "JWT signing secret, at least 32 characters."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.jwt_secret) >= 32
    error_message = "jwt_secret must be at least 32 characters."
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

variable "namespace" {
  description = "Namespace of the application"
  type        = string
}

variable "envoy_gateway_version" {
  description = "Version of the Envoy Gateway Helm chart"
  type        = string
}

variable "app_url" {
  description = "Address of the application in the browser. Used in links and as the only allowed origin of the Frontend API"
  type        = string
}

variable "db_image" {
  description = "PostgreSQL image, with its tag (version 15 or newer)"
  type        = string
}

variable "db_name" {
  description = "Name of the database"
  type        = string
}

variable "api" {
  description = "Replicas, requests and limits of the api"
  type = object({
    replicas = number
    resources = object({
      requests = object({ cpu = string, memory = string })
      limits   = object({ cpu = string, memory = string })
    })
  })
}

variable "frontend" {
  description = "Replicas, requests and limits of the frontend"
  type = object({
    replicas = number
    resources = object({
      requests = object({ cpu = string, memory = string })
      limits   = object({ cpu = string, memory = string })
    })
  })
}

variable "db" {
  description = "StorageClass and size of the database volume, and requests and limits of the database"
  type = object({
    storageClassName = string
    storageSize      = string
    resources = object({
      requests = object({ cpu = string, memory = string })
      limits   = object({ cpu = string, memory = string })
    })
  })
}

variable "migrations" {
  description = "Requests and limits of the migrations Job"
  type = object({
    resources = object({
      requests = object({ cpu = string, memory = string })
      limits   = object({ cpu = string, memory = string })
    })
  })
}

# Secrets: values in <workspace>.secrets.tfvars, which is not committed

variable "db_username" {
  description = "Database user"
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Password of the database user"
  type        = string
  sensitive   = true
}

variable "admin_username" {
  description = "Username of the Unleash admin account"
  type        = string
  sensitive   = true
}

variable "admin_password" {
  description = "Password of the Unleash admin account"
  type        = string
  sensitive   = true
}

variable "session_secret" {
  description = "Signs the login sessions, the same for every api replica"
  type        = string
  sensitive   = true
}

variable "frontend_api_tokens" {
  description = "Initial Frontend API tokens, in the format <project>:<environment>.<any text>, separated by commas"
  type        = string
  sensitive   = true
}

variable "backend_api_tokens" {
  description = "Initial Backend API tokens, in the format <project>:<environment>.<any text>, separated by commas"
  type        = string
  sensitive   = true
}

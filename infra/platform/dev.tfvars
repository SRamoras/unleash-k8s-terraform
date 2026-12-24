namespace             = "unleash"
envoy_gateway_version = "1.10.1"

app_url  = "http://localhost:8080"
db_image = "postgres:17.12-alpine3.24"
db_name  = "unleash"

api = {
  replicas = 1
  resources = {
    requests = { cpu = "100m", memory = "256Mi" }
    limits   = { cpu = "1", memory = "512Mi" }
  }
}

frontend = {
  replicas = 1
  resources = {
    requests = { cpu = "10m", memory = "32Mi" }
    limits   = { cpu = "100m", memory = "64Mi" }
  }
}

db = {
  storageClassName = "local-path"
  storageSize      = "1Gi"
  resources = {
    requests = { cpu = "100m", memory = "128Mi" }
    limits   = { cpu = "1", memory = "256Mi" }
  }
}

migrations = {
  resources = {
    requests = { cpu = "100m", memory = "256Mi" }
    limits   = { cpu = "1", memory = "512Mi" }
  }
}

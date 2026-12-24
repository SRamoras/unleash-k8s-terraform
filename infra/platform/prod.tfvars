namespace             = "unleash"
envoy_gateway_version = "1.10.1"

app_url  = "http://localhost:8080"
db_image = "postgres:17.12-alpine3.24"
db_name  = "unleash"

api = {
  replicas = 2
  resources = {
    requests = { cpu = "200m", memory = "384Mi" }
    limits   = { cpu = "1500m", memory = "768Mi" }
  }
}

frontend = {
  replicas = 2
  resources = {
    requests = { cpu = "20m", memory = "48Mi" }
    limits   = { cpu = "200m", memory = "96Mi" }
  }
}

db = {
  storageClassName = "local-path"
  storageSize      = "2Gi"
  resources = {
    requests = { cpu = "200m", memory = "256Mi" }
    limits   = { cpu = "1500m", memory = "512Mi" }
  }
}

migrations = {
  resources = {
    requests = { cpu = "100m", memory = "256Mi" }
    limits   = { cpu = "1", memory = "512Mi" }
  }
}

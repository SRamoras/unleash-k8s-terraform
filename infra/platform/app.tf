resource "helm_release" "app" {
  name      = "unleash"
  chart     = "${local.root}/chart"
  namespace = kubernetes_namespace_v1.app.metadata[0].name

  values = [yamlencode({
    # Not used by the chart. Terraform does not see changes in the files of a local
    # chart, so without this a changed template would not be deployed
    chartHash = sha1(join("", [for f in fileset("${local.root}/chart", "**") : filesha1("${local.root}/chart/${f}")]))

    images = {
      api      = docker_image.app["api"].name
      frontend = docker_image.app["frontend"].name
      db       = var.db_image
    }
    config = {
      url          = var.app_url
      databaseName = var.db_name
    }
    api        = var.api
    frontend   = var.frontend
    db         = var.db
    migrations = var.migrations
    gateway = {
      className      = "unleash-${terraform.workspace}"
      proxyNamespace = helm_release.envoy_gateway.namespace
    }
  })]

  # Helm gives a meaning to commas, braces and backslashes, so they are escaped
  set_sensitive = [
    for name, value in {
      databaseUsername  = var.db_username
      databasePassword  = var.db_password
      adminUsername     = var.admin_username
      adminPassword     = var.admin_password
      sessionSecret     = var.session_secret
      frontendApiTokens = var.frontend_api_tokens
      backendApiTokens  = var.backend_api_tokens
      } : {
      name  = "secrets.${name}"
      value = replace(value, "/([\\\\,{}])/", "\\$1")
      type  = "string"
    }
  ]

  # Ready means: tables created by the Job, and every Pod passing its probes
  wait          = true
  wait_for_jobs = true
  timeout       = 600

  # The images must be in the nodes, and the Gateway API definitions in the cluster
  depends_on = [
    null_resource.load_image,
    helm_release.envoy_gateway,
  ]
}

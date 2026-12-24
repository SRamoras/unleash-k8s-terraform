# The connection comes from the state of infra/cluster, so no kubeconfig is needed
data "terraform_remote_state" "cluster" {
  backend   = "local"
  workspace = terraform.workspace

  # "path" only applies to the default workspace
  config = {
    workspace_dir = "${path.module}/../cluster/terraform.tfstate.d"
  }
}

locals {
  cluster = data.terraform_remote_state.cluster.outputs
}

provider "kubernetes" {
  host                   = local.cluster.host
  cluster_ca_certificate = local.cluster.cluster_ca_certificate
  client_certificate     = local.cluster.client_certificate
  client_key             = local.cluster.client_key
}

provider "helm" {
  kubernetes = {
    host                   = local.cluster.host
    cluster_ca_certificate = local.cluster.cluster_ca_certificate
    client_certificate     = local.cluster.client_certificate
    client_key             = local.cluster.client_key
  }
}

# Uses the local Docker daemon (or DOCKER_HOST)
provider "docker" {}

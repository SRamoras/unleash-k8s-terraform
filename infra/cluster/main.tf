resource "minikube_cluster" "this" {
  cluster_name = "unleash-${terraform.workspace}"
  driver       = "docker"

  kubernetes_version = var.kubernetes_version

  nodes  = var.nodes
  cpus   = var.cpus
  memory = var.memory

  # The default CNI does not enforce NetworkPolicies
  cni = "calico"

  # default-storageclass is left out: local-path must be the only default.
  # minikube always turns storage-provisioner on, so without it here every plan shows a change.
  addons = [
    "metrics-server",
    "storage-provisioner",
    "storage-provisioner-rancher",
  ]
}

resource "terraform_data" "pod_network" {
  triggers_replace = minikube_cluster.this.client_certificate

  provisioner "local-exec" {
    command = "${path.module}/../../scripts/fix-pod-network.sh ${minikube_cluster.this.cluster_name}"
  }
}

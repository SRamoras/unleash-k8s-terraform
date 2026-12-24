terraform {
  required_version = "1.17.3"

  required_providers {
    minikube = {
      source  = "scott-the-programmer/minikube"
      version = "0.8.1"
    }
  }
}

provider "minikube" {
  kubernetes_version = var.kubernetes_version
}

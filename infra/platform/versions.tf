terraform {
  required_version = "1.17.3"

  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "3.6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "3.3.0"
    }
    docker = {
      source  = "kreuzwerker/docker"
      version = "4.7.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "3.3.2"
    }
  }
}

output "cluster_name" {
  description = "minikube profile this platform is deployed to, also the kubectl context"
  value       = local.cluster.cluster_name
}

output "namespace" {
  description = "Namespace of the application"
  value       = kubernetes_namespace_v1.app.metadata[0].name
}

output "images" {
  description = "Images of the application, with their tags"
  value       = { for name, image in docker_image.app : name => image.name }
}

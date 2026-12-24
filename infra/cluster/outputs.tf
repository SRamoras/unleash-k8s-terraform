output "cluster_name" {
  description = "minikube profile, also the kubectl context"
  value       = minikube_cluster.this.cluster_name
}

output "host" {
  description = "Address of the Kubernetes API"
  value       = minikube_cluster.this.host
}

output "cluster_ca_certificate" {
  description = "CA certificate of the cluster"
  value       = minikube_cluster.this.cluster_ca_certificate
  sensitive   = true
}

output "client_certificate" {
  description = "Client certificate for the Kubernetes API"
  value       = minikube_cluster.this.client_certificate
  sensitive   = true
}

output "client_key" {
  description = "Client key for the Kubernetes API"
  value       = minikube_cluster.this.client_key
  sensitive   = true
}

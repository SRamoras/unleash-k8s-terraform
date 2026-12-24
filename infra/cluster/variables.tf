variable "kubernetes_version" {
  description = "Kubernetes version of the cluster, with the leading v"
  type        = string
}

variable "nodes" {
  description = "Number of nodes"
  type        = number
}

variable "cpus" {
  description = "CPUs of each node"
  type        = number
}

variable "memory" {
  description = "Memory of each node, with its unit (for example 4096mb)"
  type        = string
}

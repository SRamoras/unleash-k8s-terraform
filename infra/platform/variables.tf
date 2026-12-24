variable "namespace" {
  description = "Namespace of the application"
  type        = string
}

variable "envoy_gateway_version" {
  description = "Version of the Envoy Gateway Helm chart"
  type        = string
}

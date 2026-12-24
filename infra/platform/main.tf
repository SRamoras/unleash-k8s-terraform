resource "kubernetes_namespace_v1" "app" {
  metadata {
    name = var.namespace
  }
}

# Also installs the Gateway API definitions (GatewayClass, Gateway, HTTPRoute)
resource "helm_release" "envoy_gateway" {
  name             = "envoy-gateway"
  repository       = "oci://docker.io/envoyproxy"
  chart            = "gateway-helm"
  version          = var.envoy_gateway_version
  namespace        = "envoy-gateway-system"
  create_namespace = true

  wait    = true
  timeout = 600
}

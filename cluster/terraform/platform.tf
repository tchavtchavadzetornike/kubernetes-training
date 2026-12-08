# Default StorageClass for the training's PersistentVolumeClaims (EBS gp3, encrypted)
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name        = "gp3"
    annotations = { "storageclass.kubernetes.io/is-default-class" = "true" }
  }
  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true
  parameters             = { type = "gp3", encrypted = "true" }

  depends_on = [aws_eks_addon.ebs_csi]
}

# Traefik ingress controller behind an internet-facing NLB, port 80 only
resource "helm_release" "traefik" {
  name             = "traefik"
  repository       = "https://traefik.github.io/charts"
  chart            = "traefik"
  version          = "43.1.0"
  namespace        = "traefik"
  create_namespace = true
  wait             = true
  timeout          = 600

  values = [yamlencode({
    ports = {
      websecure = { expose = { default = false } } # no certificate/domain -> HTTP only
    }
    service = {
      # type LoadBalancer is the chart default
      annotations = {
        "service.beta.kubernetes.io/aws-load-balancer-type"   = "nlb"
        "service.beta.kubernetes.io/aws-load-balancer-scheme" = "internet-facing"
      }
    }
  })]

  # destroy order: traefik (-> NLB deleted) -> wait 90s -> subnets/IGW
  depends_on = [aws_eks_addon.coredns, aws_eks_addon.vpc_cni, aws_eks_addon.kube_proxy, time_sleep.lb_cleanup]
}

# On destroy: give AWS time to delete the NLB before the VPC/subnets are removed
resource "time_sleep" "lb_cleanup" {
  destroy_duration = "90s"
  depends_on       = [aws_subnet.public, aws_internet_gateway.this, aws_route_table_association.public]
}

data "kubernetes_service_v1" "traefik" {
  metadata {
    name      = "traefik"
    namespace = "traefik"
  }
  depends_on = [helm_release.traefik]
}

# Lets students manage Traefik routes - bound per namespace in students.tf
resource "kubernetes_cluster_role_v1" "traefik_edit" {
  metadata { name = "training-traefik-edit" }
  rule {
    api_groups = ["traefik.io"]
    resources  = ["ingressroutes", "middlewares"]
    verbs      = ["*"]
  }
  depends_on = [helm_release.traefik]
}

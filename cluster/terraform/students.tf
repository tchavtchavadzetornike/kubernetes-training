# One namespace per participant with quota, limits, RBAC and an own kubeconfig.
resource "kubernetes_namespace_v1" "student" {
  for_each = toset(var.students)
  metadata {
    name   = each.key
    labels = { training = "true" }
  }
  # deleted BEFORE the platform -> PVCs/EBS volumes are cleaned up while the CSI driver still runs
  depends_on = [kubernetes_storage_class_v1.gp3, helm_release.traefik]
}

resource "kubernetes_resource_quota_v1" "student" {
  for_each = kubernetes_namespace_v1.student
  metadata {
    name      = "training"
    namespace = each.key
  }
  spec {
    hard = {
      pods                     = "25"
      "requests.cpu"           = "3"
      "requests.memory"        = "5Gi"
      "limits.memory"          = "12Gi"
      persistentvolumeclaims   = "4"
      "requests.storage"       = "8Gi"
      "services.loadbalancers" = "0"
      "services.nodeports"     = "0"
    }
  }
}

# The training YAMLs set no resources -> sensible defaults
resource "kubernetes_limit_range_v1" "student" {
  for_each = kubernetes_namespace_v1.student
  metadata {
    name      = "training"
    namespace = each.key
  }
  spec {
    limit {
      type            = "Container"
      default_request = { cpu = "100m", memory = "256Mi" }
      default         = { memory = "1Gi" }
    }
  }
}

resource "kubernetes_service_account_v1" "student" {
  for_each = kubernetes_namespace_v1.student
  metadata {
    name      = "student"
    namespace = each.key
  }
}

# Long-lived token; revoked automatically when the namespace is destroyed
resource "kubernetes_secret_v1" "student_token" {
  for_each = kubernetes_service_account_v1.student
  metadata {
    name        = "student-token"
    namespace   = each.key
    annotations = { "kubernetes.io/service-account.name" = each.value.metadata[0].name }
  }
  type                           = "kubernetes.io/service-account-token"
  wait_for_service_account_token = true
}

# Full rights inside the own namespace (built-in "admin" cannot change quotas)
resource "kubernetes_role_binding_v1" "student_admin" {
  for_each = kubernetes_service_account_v1.student
  metadata {
    name      = "student-admin"
    namespace = each.key
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "admin"
  }
  subject {
    kind      = "ServiceAccount"
    name      = "student"
    namespace = each.key
  }
}

resource "kubernetes_role_binding_v1" "student_traefik" {
  for_each = kubernetes_service_account_v1.student
  metadata {
    name      = "student-traefik"
    namespace = each.key
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.traefik_edit.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = "student"
    namespace = each.key
  }
}

# kubeconfigs/<name>.kubeconfig -> send one file to each participant
resource "local_sensitive_file" "student_kubeconfig" {
  for_each        = kubernetes_secret_v1.student_token
  filename        = "${path.module}/../kubeconfigs/${each.key}.kubeconfig"
  file_permission = "0600"
  content = yamlencode({
    apiVersion = "v1"
    kind       = "Config"
    clusters = [{
      name    = var.project
      cluster = { server = aws_eks_cluster.this.endpoint, "certificate-authority-data" = aws_eks_cluster.this.certificate_authority[0].data }
    }]
    users             = [{ name = each.key, user = { token = each.value.data.token } }]
    contexts          = [{ name = var.project, context = { cluster = var.project, user = each.key, namespace = each.key } }]
    "current-context" = var.project
  })
}

# Admin kubeconfig for the trainer (uses your SSO session, contains no secret)
resource "local_file" "admin_kubeconfig" {
  filename        = "${path.module}/../kubeconfigs/admin.kubeconfig"
  file_permission = "0600"
  content = yamlencode({
    apiVersion = "v1"
    kind       = "Config"
    clusters = [{
      name    = var.project
      cluster = { server = aws_eks_cluster.this.endpoint, "certificate-authority-data" = aws_eks_cluster.this.certificate_authority[0].data }
    }]
    users = [{ name = "admin", user = { exec = {
      apiVersion = local.kube_exec.api_version
      command    = local.kube_exec.command
      args       = local.kube_exec.args
    } } }]
    contexts          = [{ name = "${var.project}-admin", context = { cluster = var.project, user = "admin" } }]
    "current-context" = "${var.project}-admin"
  })
}

output "training_host" {
  description = "Hostname for the participants: http://<training_host>/<namespace>/"
  value       = try(data.kubernetes_service_v1.traefik.status[0].load_balancer[0].ingress[0].hostname, "pending - run terraform refresh in a minute")
}

output "student_urls" {
  value = { for s in var.students : s => "http://${try(data.kubernetes_service_v1.traefik.status[0].load_balancer[0].ingress[0].hostname, "<pending>")}/${s}/" }
}

output "kubeconfigs" {
  value = abspath("${path.module}/../kubeconfigs")
}

output "node_count" {
  value = local.node_count
}

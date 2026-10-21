
# ---------------------------------------------------------------------------
# Couche 00 - Outputs
# Informations du cluster Kubernetes
# ---------------------------------------------------------------------------

# 1. Contexte kubectl
output "contexte_kubectl" {
  description = "Contexte kubectl du cluster Kubernetes"
  value       = "kind-${var.nom_cluster}"
}

# 2. Adresse de l'API Kubernetes
output "endpoint" {
  description = "Adresse de l'API Kubernetes"
  value       = kind_cluster.velocite.endpoint
}

# 3. Chemin du fichier kubeconfig
output "kubeconfig_path" {
  description = "Chemin du fichier kubeconfig genere par kind"
  value       = kind_cluster.velocite.kubeconfig_path
}

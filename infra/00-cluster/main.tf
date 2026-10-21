
# ---------------------------------------------------------------------------
# Couche 00 - le cluster.
#
# Compute : un control-plane et des workers (des conteneurs Docker, ici).
# Réseau  : sous-réseaux des pods et des services, ports publiés sur le poste.
# Stockage : la classe de stockage "standard" de kind (local-path), utilisée
#            par les volumes persistants des bases.
#
# Cette couche change rarement. La détruire détruit tout ce qui est au-dessus.
# ---------------------------------------------------------------------------

resource "kind_cluster" "velocite" {

  # 1. Nom du cluster et image Kubernetes
  name       = var.nom_cluster
  node_image = var.image_noeud

  # 2. Attendre que le cluster soit prêt
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    # 3. Configuration réseau
    networking {
      pod_subnet     = "10.244.0.0/16"
      service_subnet = "10.96.0.0/12"
    }

    # 4. Noeud control-plane
    node {
      role = "control-plane"

      # Publication dynamique des ports
      dynamic "extra_port_mappings" {
        for_each = var.ports_exposes

        content {
          container_port = extra_port_mappings.value.node_port
          host_port      = extra_port_mappings.value.port_poste
          listen_address = "127.0.0.1"
        }
      }
    }

    # 5. Creation des noeuds workers
    dynamic "node" {
      for_each = range(var.nb_workers)

      content {
        role = "worker"

        # Etiquette des workers
        kubeadm_config_patches = [
          <<-EOT
          kind: JoinConfiguration
          nodeRegistration:
            kubeletExtraArgs:
              node-labels: "velocite.fr/pool=applicatif"
          EOT
        ]
      }
    }
  }
}

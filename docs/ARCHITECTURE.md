# Architecture cible de VéloCité sur Kubernetes

A FAIRE. Un croquis le lundi (atelier 1), la version finale le mercredi
(après l'atelier 5). Ce document se lit avant `DEPLOIEMENT.md` et
`RUNBOOK.md` : ce qui tourne, où, et pourquoi.

## Vue d'ensemble

Un schéma : les services, qui appelle qui, ce qui vient du poste. Lundi, un
croquis à partir de l'inventaire ; mercredi, les namespaces s'y ajoutent.

Le schéma s'écrit en Mermaid, un format texte que GitHub affiche comme un
dessin. Les flèches se génèrent à partir de la section 2 de l'inventaire,
depuis le dossier `app` :

Windows :

```powershell
$c = docker compose --profile "*" config --format json | ConvertFrom-Json
foreach ($s in $c.services.PSObject.Properties) {
  foreach ($d in $s.Value.depends_on.PSObject.Properties) {
    "  {0} --> {1}" -f $s.Name, $d.Name } }
```

macOS et Linux :

```bash
docker compose --profile "*" config --format json | jq -r '.services | to_entries[]
  | .key as $s | (.value.depends_on // {}) | keys[] | "  \($s) --> \(.)"'
```

Collez les lignes sous `flowchart LR`, puis ajoutez ce que les dépendances ne
disent pas : le poste qui appelle nginx sur 8443, les trois réseaux
(`docker compose config --networks`). Exemple de forme, sans rapport avec
VéloCité :

```mermaid
flowchart LR
  poste([Poste]) -- 443 --> web
  web --> mailer
  mailer --> smtp
```

Votre schéma :

```mermaid
flowchart LR
poste([Poste]) -- 8443 --> nginx

    subgraph ReseauFrontal["Réseau frontal"]
        nginx
    end

    subgraph ReseauAppli["Réseau appli"]
        api
        ingest
        loadgen
        batch
        verif
    end

    subgraph ReseauDonnees["Réseau donnees"]
        postgres[(postgres)]
        redis[(redis)]
        garage[(garage)]
        init-stockage
        seed
    end
 api --> postgres
  api --> redis
  api --> seed
  ingest --> postgres
  init-stockage --> garage
  loadgen --> nginx
  nginx --> api
  nginx --> ingest
  seed --> init-stockage
  seed --> postgres
```

## Les layers d'infrastructure

| Layer | Dossier | Rôle |
|---|---|---|
| Cluster | `infra/00-cluster` | Création et configuration du cluster Kubernetes local kind |
| Environnements | `infra/20-env` | Configuration des namespaces DEV et PROD avec OpenTofu |
| Sécurité et secrets | `infra/20-env/modules` | Gestion des quotas, restrictions de sécurité, politiques réseau, secrets et certificats |
| Socle applicatif | `deploy/base` | Manifestes Kubernetes communs aux deux environnements |
| DEV | `deploy/overlays/dev` | Configuration de développement : API 2.2.0, NodePort 30443 |
| PROD | `deploy/overlays/prod` | Configuration de production : API 2.2.0, NodePort 30444, HPA et PDB |
## Les deux environnements

```mermaid
flowchart TB
    PC["Poste Windows"]

    subgraph KIND["Cluster Kubernetes local - kind"]
        direction LR

        subgraph DEV["Namespace velocite-dev"]
            ND["Nginx<br/>HTTPS : 8443"]
            AD["API 2.2.0<br/>1 réplica"]
            ID["Ingest<br/>1 réplica"]
            DD[("PostgreSQL / Redis / Garage")]

            ND --> AD
            AD --> DD
            ID --> DD
        end

        subgraph PROD["Namespace velocite-prod"]
            NP["Nginx<br/>HTTPS : 9443<br/>2 réplicas"]
            AP["API 2.2.0<br/>HPA : 2 à 4 réplicas"]
            IP["Ingest<br/>2 réplicas"]
            DP[("PostgreSQL / Redis / Garage")]

            NP --> AP
            AP --> DP
            IP --> DP
        end
    end

    PC -->|"localhost:8443"| ND
    PC -->|"localhost:9443"| NP

    HPA["HPA<br/>CPU cible : 70 %"] -.-> AP
    PDB["3 PDB<br/>minAvailable : 1"] -.-> PROD
```

| Paramètre | DEV | PROD |
|---|---|---|
| Infrastructure | Cluster Kubernetes local kind | Même cluster Kubernetes local kind |
| Namespace | `velocite-dev` | `velocite-prod` |
| OpenTofu | Workspace `dev` | Workspace `prod` |
| Kustomize | `deploy/overlays/dev` | `deploy/overlays/prod` |
| Accès HTTPS | `localhost:8443` | `localhost:9443` |
| NodePort | `30443` | `30444` |
| Version API | `2.2.0` | `2.2.0` |
| API | 1 réplica | HPA : 2 à 4 réplicas |
| Ingest / Nginx | 1 réplica chacun | 2 réplicas chacun |
| Disponibilité | Sans PDB spécifique | 3 PDB, `minAvailable: 1` |

## Ce qui garde la plateforme durcie
Les environnements DEV et PROD conservent les mesures de sécurité mises en place lors des ateliers précédents :

- **Pod Security `restricted`** : restrictions sur les privilèges des pods.
- **Conteneurs non-root** : exécution sans utilisateur administrateur.
- **NetworkPolicies** : refus des communications par défaut et autorisation uniquement des flux nécessaires, notamment le DNS.
- **Secrets Kubernetes** : secrets distincts par environnement, créés par OpenTofu et montés dans les conteneurs.
- **TLS** : accès HTTPS via Nginx et refus de TLS 1.1.
- **Authentification et habilitations** : JWT et contrôle des accès selon les rôles.
- **ResourceQuota et LimitRange** : encadrement de la consommation des ressources.
- **Déploiement déclaratif** : OpenTofu et Kustomize comme sources de configuration.

Lors du passage de l'API 2.1.0 à 2.2.0, l'absence de la variable obligatoire `TRIPS_CACHE_TTL` a provoqué un `CrashLoopBackOff` en DEV. La correction a été réalisée dans les manifests Kustomize, puis validée en DEV avant son déploiement en PROD.

Les tests `smoke.ps1` ont réussi sur les deux environnements (12 contrôles chacun). Les commandes `kubectl diff -k` n'ont révélé aucune différence.
## La supervision
La supervision de VéloCité est déployée dans le namespace Kubernetes `observabilite` à l'aide d'OpenTofu, depuis la couche `infra/10-outils`.

**Prometheus** collecte les métriques des services applicatifs, du client témoin (loadgen), des ressources Kubernetes et du bilan quotidien. Il évalue les règles d'alerte définies dans `observability/regles/alertes.yaml`.

**Alertmanager** centralise les alertes déclenchées. **Grafana** permet de visualiser les métriques à travers le tableau de bord `observability/dashboards/velocite.json`, notamment la disponibilité du client témoin par route, avec un objectif SLO de 99 %.

**Loki et Alloy** assurent la collecte et la consultation des logs lorsque le profil de déploiement les active.

Les alertes couvrent l'indisponibilité des services, les mises à jour bloquées, les échecs ou retards du bilan quotidien, le dépassement du taux d'erreur du client témoin et les extractions importantes du rôle Data Scientist.

Les règles Prometheus et les tableaux de bord Grafana sont versionnés dans Git. Leur déploiement est géré par OpenTofu afin de conserver une configuration reproductible.

Les procédures de diagnostic et de résolution sont documentées dans `docs/RUNBOOK.md`.
## Les choix et ce qu'on a écarté

| Choix | Écarté | Pourquoi |
|---|---|---|
| | | |
| Un reverse-proxy unique (nginx) en frontal | Ouvrir les ports de l'API directement vers l'exterieur | Ca evite d'exposer trop de ports et centralise la gestion du HTTPS |
| Decouper en 3 reseaux Docker | Tout mettre dans un seul grand reseau par defaut | Ca empeche un attaquant qui rentre sur un service de voir directement toutes les bases |
| Faire des jobs Compose a part (seed, init) | Mettre les scripts d'initialisation dans le demarrage de l'api | Ca separe proprement la creation des tables et buckets du code qui tourne en continu |

## Ce qui reste hors périmètre

- La haute disponibilité sur plusieurs serveurs distants et la gestion des pannes materielles.
- La sauvegarde automatique hors site et la centralisation complete des logs avec un outil comme Grafana Loki.


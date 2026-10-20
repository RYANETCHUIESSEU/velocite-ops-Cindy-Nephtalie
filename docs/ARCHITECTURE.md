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

| Layer | Dossier | Ce qu'il crée | Fréquence |
|---|---|---|---|
| | | | |
| socle | infra/k8s/socle | Les namespaces de base et les regles reseau globales | Une seule fois a l'installation |
| stockage | infra/k8s/stockage | Les volumes persistants (disques pour postgres et garage) | Tres rarement |
| secrets | infra/k8s/secrets | La connexion au coffre de secrets et les certificats TLS | Quand on change ou tourne une cle |
| appli | infra/k8s/appli | Les deployments de l'api, d'ingest et de nginx | Souvent, a chaque mise a jour de code |
| jobs | infra/k8s/jobs | Le peuplement seed et le batch planifié | Selon le cron ou au deploiement |
## Les deux environnements

| | dev | prod |
|---|---|---|
| | | |
| Hebergement | Mon PC en local avec Docker Compose | Un vrai cluster Kubernetes managé dans le cloud |
| Secrets | Generés sur mon disque avec un script | Injectés depuis un coffre-fort cloud securisé (Vault) |
| Certificats | Faux certificats auto-signés pour le TP | Vrais certificats reconnus (Let's Encrypt) |
| Stockage | Garage qui tourne dans un conteneur | Stockage managé cloud (type AWS S3 ou Azure Blob) |
| Droits BDD | Compte postgres par defaut avec tous les droits | Un utilisateur specifique par service avec acces limités |
| Logs | Mode verbeux DEBUG pour tester | Mode restreint INFO pour eviter de saturer |

## Ce qui garde la plateforme durcie

## La supervision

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


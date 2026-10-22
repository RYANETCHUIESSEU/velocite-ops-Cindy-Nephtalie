# Paramètres de la plateforme

A FAIRE, mardi et mercredi. Tout ce qui se règle, l'endroit où on le règle,
les écarts entre dev et prod. Règle : un paramètre a un seul endroit où on
le modifie.

## Couche 00 - le cluster

| Variable | Défaut | Rôle |
|---|---|---|
| | | |

## Couche 10 - les outils

## Couche 20 - un environnement

| Variable | dev | prod | Rôle |
|---|---|---|---|
| | | | |

## Les secrets

| Secret Kubernetes | Clés | Lu par |
|---|---|---|
| | | |

## Les applications

| Paramètre | dev | prod | Où |
|---|---|---|---|
| VELOCITE_ENV | dev | prod | deploy/overlays/dev/api-env.yaml et deploy/overlays/prod/api-env.yaml |
| TRIPS_CACHE_TTL | 60 | 60 | deploy/overlays/dev/api-env.yaml et deploy/overlays/prod/api-env.yaml |
| Image API | velocite/api:2.2.0 | velocite/api:2.2.0 | deploy/overlays/dev/kustomization.yaml et deploy/overlays/prod/kustomization.yaml |
| Namespace | velocite-dev | velocite-prod | deploy/overlays/dev/kustomization.yaml et deploy/overlays/prod/kustomization.yaml |
| Réplicas ingest | 1 | 2 | deploy/base et deploy/overlays/prod/kustomization.yaml |
| Réplicas nginx | 1 | 2 | deploy/base et deploy/overlays/prod/kustomization.yaml |
| Réplicas API | Manifeste DEV | HPA : 2 à 4 | deploy/overlays/prod/disponibilite.yaml |
| HTTPS local | localhost:8443 | localhost:9443 | deploy/overlays/dev et deploy/overlays/prod |

## Le bilan quotidien
Le bilan quotidien VéloCité est orchestré avec Argo Workflows dans le namespace `velocite-dev`.

Les paramètres sont définis dans deux fichiers :
- `workflows/bilan-quotidien.yaml` : définition du workflow et des étapes.
- `workflows/cron-bilan.yaml` : planification automatique.

| Paramètre | Valeur | Où le modifier | Rôle |
|---|---|---|---|
| Namespace | velocite-dev | Commandes Argo et Kubernetes | Environnement d'exécution du bilan |
| WorkflowTemplate | bilan-quotidien | workflows/bilan-quotidien.yaml | Définit le DAG du bilan |
| Étapes | extract → check → aggregate → publish | workflows/bilan-quotidien.yaml | Ordre des traitements |
| Date | Paramètre `date` | Paramètres du WorkflowTemplate ou commande `argo submit` | Date du bilan à traiter |
| BATCH_FAIL_RATE | 0 | workflows/bilan-quotidien.yaml | Désactive les échecs simulés en fonctionnement normal |
| Code de relance | 75 | workflows/bilan-quotidien.yaml | Relance uniquement les échecs temporaires |
| Nombre de relances | 3 | workflows/bilan-quotidien.yaml | Limite les nouvelles tentatives |
| Backoff | 30 s, facteur 2, maximum 120 s | workflows/bilan-quotidien.yaml | Espacement progressif des relances |
| Mutex | bilan-quotidien | workflows/bilan-quotidien.yaml | Empêche deux bilans simultanés |
| Durée maximale | 1800 secondes | workflows/bilan-quotidien.yaml | Limite une exécution à 30 minutes |
| Notification de fin | signaler | workflows/bilan-quotidien.yaml | Exécutée à la fin du workflow avec `onExit` |
| Planification | 30 2 * * * | workflows/cron-bilan.yaml | Exécution quotidienne à 2 h 30 |
| Fuseau horaire | Europe/Paris | workflows/cron-bilan.yaml | Prend en compte les changements d'heure |
| Chevauchement Cron | Forbid | workflows/cron-bilan.yaml | Interdit le chevauchement des exécutions planifiées |
| Délai de rattrapage | 3600 secondes | workflows/cron-bilan.yaml | Autorise un rattrapage dans l'heure |
| Historique des succès | 3 | workflows/cron-bilan.yaml | Conserve les dernières exécutions réussies |
| Historique des échecs | 5 | workflows/cron-bilan.yaml | Conserve les dernières exécutions échouées |

### Vérifications

Vérifier le WorkflowTemplate :

```powershell
argo lint --offline workflows/bilan-quotidien.yaml
```

Vérifier la planification déployée :

```powershell
argo -n velocite-dev cron get bilan-quotidien
```

Lancer manuellement un bilan :

```powershell
argo -n velocite-dev submit --from workflowtemplate/bilan-quotidien -p date=2026-03-12 --watch
```

Contrôler l'idempotence :

```powershell
.\scripts\compter-bilan.ps1
```

Pour la date de test `2026-03-12`, le résultat attendu est de 33 lignes, même après plusieurs exécutions.

**Remarque Windows :** `argo lint --offline` peut signaler `unknown time zone Europe/Paris` pour le CronWorkflow si les données de fuseaux horaires sont absentes de l'installation locale. La configuration doit conserver `Europe/Paris` et être vérifiée sur le cluster.

## Les alertes

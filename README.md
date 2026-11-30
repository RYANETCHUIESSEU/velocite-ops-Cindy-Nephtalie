# velocite-ops

Le dépôt d'exploitation de **VéloCité v2**, la plateforme de mobilité partagée
durcie au module Sécurité 1. Cette semaine, vous la rendez reproductible : un
cluster Kubernetes local, deux environnements, un bilan quotidien orchestré,
une supervision. Tout sera décrit dans ce dépôt ; rien ne se crée à la main.

**Plateforme pédagogique. Données inventées, aucun secret réel, aucun secret
dans ce dépôt.**

## Ce dépôt grandit chaque soir

Vous ne recevez que ce dont vous avez besoin le jour même. Chaque soir, le
dépôt du cours reçoit un commit et un tag avec les fichiers du lendemain :
des fichiers neufs uniquement, jamais une modification de ce que vous avez
écrit.

| Tag | Journée | Ce qui arrive |
|---|---|---|
| `j1` | lundi | `app/` (VéloCité v2), `docs/INVENTAIRE.md`, `docs/ARCHITECTURE.md`, la CI à compléter |
| `j2` | mardi | `infra/` (OpenTofu), les scripts de déploiement, `docs/DEPLOIEMENT.md`, `docs/PARAMETRES.md` |
| `j3` | mercredi | `deploy/` (Kustomize), les tests de fumée, `docs/RUNBOOK.md` |
| `j4` | jeudi | `workflows/` (Argo), les tests des alertes |
| `j5` | vendredi | `observability/tests/slo_test.yaml` (atelier 9), `scripts/sauvegarder.ps1` et `scripts/restaurer.ps1` à compléter, `scripts/donnees-du-jour.ps1` et `scripts/panne.ps1` fournis (atelier 10), `infra/00-cloud-hetzner/` à compléter (`reseau.tf`, `calcul.tf`, `user_data.sh.tftpl`), `scripts/cloud.ps1` et la vérification `verifier.ps1 -Atelier 11 -AvantMonter` (atelier 11, hors grille) |

## Récupérer l'apport du jour

Chaque matin, depuis la racine de votre dépôt (remplacez `j2` par le tag du
jour) :

```
git pull --no-rebase --no-edit cours j2
git push
```

La première commande fusionne l'apport du cours dans votre travail ; la
seconde l'envoie sur votre dépôt. La commande est la même sous Windows, macOS
et Linux.

## Démarrer VéloCité, lundi

Depuis le dossier `app`. La procédure complète et les problèmes courants
sont dans `app/README.md`.

Windows (PowerShell) :

```powershell
./scripts/init-secrets.ps1
docker compose up -d
```

macOS et Linux (Terminal) :

```bash
./scripts/init-secrets.sh
docker compose up -d
```

À partir de mardi, toute la plateforme se monte par `scripts/up.ps1`, que
vous écrivez au fil des ateliers.

## Les preuves

Pour chaque affirmation, la commande qui la prouve et ce qu'elle affiche.
Les commandes se lancent depuis la racine du dépôt, dans PowerShell, avec la
phrase du state définie : `$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"`.

| Ce qu'on affirme | Commande | Ce qu'on doit voir |
|---|---|---|
| La plateforme renaît depuis zéro en une commande | `kind delete cluster --name velocite` puis `./scripts/up.ps1 -Env dev` | Les étapes Cluster, Images, Outils, Environnement, Applications, Bilan quotidien et Tests de fumée se terminent, puis le relevé des durées (environ 12 min à froid, mesuré le 30 novembre) |
| Un second passage ne change rien | `./scripts/up.ps1 -Env dev -SansImages -Controle` | `No changes. Your infrastructure matches the configuration.` sur chaque couche, puis le contrôle d'idempotence terminé sans erreur (22 s) |
| Le durcissement tient sur le cluster | `./scripts/smoke.ps1 -Env dev -Strict` | 12 lignes OK (TLS 1.1 refusé, route sans token en 401, pièce d'identité refusée en 403, aucun conteneur en root, Pod Security restricted, PostgreSQL injoignable depuis un pod non autorisé), puis `Tous les contrôles sont passés` |
| Une mise à jour qui casse ne coupe pas le service | Voir `docs/RUNBOOK.md`, section Retour arrière : la 2.2.0 déployée en dev laisse un nouveau pod en `CrashLoopBackOff` ; retour arrière en remettant `newTag: 2.1.0` dans `deploy/overlays/dev/kustomization.yaml`, puis `kubectl apply -k deploy/overlays/dev`, puis `kubectl -n velocite-dev rollout status deployment/api --timeout=120s`, `./scripts/smoke.ps1 -Env dev` et `kubectl diff -k deploy/overlays/dev` | Pendant l'échec, l'ancien pod reste prêt (stratégie `RollingUpdate`) ; après le retour arrière, le rollout réussit, les tests de fumée sont OK et le diff est vide (code de sortie 0) |
| Le bilan reprend sans dupliquer | `./scripts/compter-bilan.ps1`, puis `argo -n velocite-dev submit --from workflowtemplate/bilan-quotidien -p date=2026-03-12 --watch`, puis `./scripts/compter-bilan.ps1` | Bilan `Succeeded` en environ 1 min 10 (extract, check, aggregate, publish, puis signaler) et le même nombre de lignes avant et après (33 pour le 2026-03-12) |
| Les alertes se déclenchent quand il faut | `./scripts/promtool.ps1 test rules observability/tests/slo_test.yaml`, puis en vrai `kubectl -n velocite-dev scale deployment/api --replicas=0` | `SUCCESS` au test ; en vrai, `BudgetErreurConsommeVite` passe pending puis firing vers 9 minutes ; après `kubectl -n velocite-dev scale deployment/api --replicas=1`, elle retombe 4 à 5 minutes plus tard |

Limite assumée : la plateforme se monte sur le poste de chaque membre avec
kind ; la couche cloud (`infra/00-cloud-hetzner/`) est un atelier hors grille,
non finalisé dans ce dépôt.

# Déployer VéloCité depuis zéro

A FAIRE, commencé le mardi, complété chaque jour. Le test : un binôme qui
n'a jamais vu ce dépôt monte la plateforme en suivant ce document, sans
vous poser de question. Toutes les commandes pour PowerShell (Windows, macOS
ou Linux), depuis la racine du dépôt.

## 1. Ce qu'il faut sur le poste

Le module marche sous Windows, sous macOS (processeur Intel ou Apple) et
sous Linux (processeur Intel ou AMD). Les scripts du dépôt se lancent dans
PowerShell : Windows PowerShell 5.1, fourni avec Windows, ou PowerShell 7
(commande `pwsh`) sous macOS et Linux. Les chemins s'écrivent avec des barres obliques
(`./scripts/up.ps1`) : c'est la forme qui marche sur les deux.

| Outil | Version | Rôle |
|---|---|---|
| Docker | Windows, macOS : Docker Desktop à jour (Windows : moteur WSL 2) ; Linux : Docker Engine et le plugin Compose | construit les images, fait tourner les nodes kind |
| PowerShell | Windows : 5.1, fourni ; macOS : 7, `brew install --cask powershell` ; Linux : 7, learn.microsoft.com, "Installer PowerShell sur Linux" | les scripts |
| Git | Windows : Git pour Windows ; macOS : `xcode-select --install` ; Linux : `sudo apt install git` | versionne le dépôt ; fournit le `diff` de `kubectl diff` sous Windows |
| kind | 0.33.0 | le cluster Kubernetes local |
| OpenTofu | 1.13.1 | l'infrastructure décrite en code |
| kubectl | 1.37.1 | le client Kubernetes |
| argo | 4.1.5 | le client Argo Workflows |

Les quatre derniers s'installent d'un coup, à version fixe et hash
vérifié, depuis la racine du dépôt (sous macOS et Linux : `pwsh
./scripts/installer-outils.ps1`) :

```powershell
./scripts/installer-outils.ps1
# fermez puis rouvrez PowerShell, puis :
kind version ; tofu version ; kubectl version --client ; argo version --short
(Get-Command kubectl).Source     # doit contenir velocite-outils
```

Le script ajoute aussi une ligne à votre profil PowerShell (et, sous macOS
et Linux, à `~/.zshrc` ou `~/.bashrc`) : sans elle, le `kubectl` de Docker
Desktop, plus ancien, passerait avant le vôtre. Hors de PowerShell, la
vérification s'écrit `command -v kubectl`.

Mémoire : 8 Go alloués à Docker Desktop au minimum, 12 Go conseillés.
Réglage : Docker Desktop, Settings, Resources. Sous Linux, Docker Engine
utilise directement la mémoire du poste.

Différences entre les deux systèmes :

| | Windows | macOS et Linux |
|---|---|---|
| Dossier de travail conseillé | `C:\cours` | `~/cours` |
| Appel HTTPS en ligne de commande | `curl.exe` (dans PowerShell 5.1, `curl` désigne autre chose) | `curl` |
| Scripts refusés ("l'exécution de scripts est désactivée") | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, une fois | sans objet |
| La phrase du state, hors PowerShell | sans objet | `read -rs TF_VAR_phrase_etat; export TF_VAR_phrase_etat` |

Kubernetes ne démarre que si Docker tourne en cgroup v2. Vérification :
`docker info --format '{{.CgroupVersion}}'` doit répondre `2`. Sous
macOS, c'est toujours le cas avec un Docker Desktop à jour ; sous Linux,
avec toute distribution de moins de trois ans. Sous Windows,
s'il répond `1`, mettez d'abord Docker Desktop à jour ; si c'est toujours
`1`, créez `%USERPROFILE%\.wslconfig` avec ces deux lignes, puis
`wsl --shutdown` et relancez Docker Desktop :

```
[wsl2]
kernelCommandLine = cgroup_no_v1=all
```

`up.ps1` fait ce contrôle et s'arrête avec ce message plutôt qu'avec
une erreur de kubeadm.

## 2. La phrase de passe du state

Avant de déployer les outils partagés, définir une phrase de passe
d'au moins 16 caractères dans PowerShell :

```powershell
$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
```

La phrase est saisie après l'exécution de la commande.

Elle ne doit jamais être ajoutée au dépôt Git ni partagée.
La variable d'environnement reste disponible dans la session
PowerShell courante.

En cas d'ouverture d'un nouveau terminal, il faut la définir
à nouveau avant de travailler avec les couches qui l'utilisent.



## 3. Tout monter, en une commande

Depuis la racine du dépôt, vérifier que Docker Desktop est démarré.

Définir la phrase de chiffrement du state :

```powershell
$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
```

Déployer la plateforme DEV :

```powershell
./scripts/up.ps1 -Env dev
```

Le script automatise les étapes suivantes :

1. Création du cluster Kubernetes avec Kind et OpenTofu.
2. Construction et chargement des images Docker.
3. Installation des outils partagés : Prometheus, Grafana, Loki, Alloy, Argo Workflows et Metrics Server.
4. Création et sécurisation de l'environnement DEV.
5. Déploiement des applications avec Kustomize.
6. Installation du workflow de bilan quotidien.
7. Exécution des tests de fumée en mode strict.

Le résultat attendu est la réussite de toutes les étapes, suivie du relevé des durées et du message :

```text
Tous les contrôles sont passés.
```

Vérifier la disponibilité du cluster :

```powershell
kubectl get nodes
kubectl get pods -A
```

### Vérifier l'idempotence

Sur le cluster déjà déployé, relancer :

```powershell
./scripts/up.ps1 -Env dev -SansImages -Controle
```

Le paramètre `-SansImages` évite de reconstruire et de recharger les images déjà présentes dans le cluster.

Le paramètre `-Controle` vérifie les trois couches OpenTofu avec `tofu plan -detailed-exitcode`, puis les manifestes Kubernetes avec `kubectl diff -k`.

Résultat attendu : aucun changement à appliquer et un code de sortie 0 pour chaque contrôle.

### Déployer l'environnement PROD

```powershell
./scripts/up.ps1 -Env prod
```



## 4. Les étapes, une par une

### Étape 1 — Démarrer Docker

Vérifier que Docker Desktop est lancé.

Depuis PowerShell :

```powershell
docker info
```

Docker doit répondre sans erreur.

### Étape 2 — Installer les outils

Depuis la racine du dépôt :

```powershell
./scripts/installer-outils.ps1
```

Vérifier les outils :

```powershell
kind version
tofu version
kubectl version --client
argo version --short
```

### Étape 3 — Créer le cluster Kubernetes

Se placer dans la couche 00 :

```powershell
cd ./infra/00-cluster
```

Initialiser et vérifier la configuration :

```powershell
tofu init
tofu fmt
tofu validate
tofu plan
```

Résultat attendu lors du premier déploiement :

```text
Plan: 1 to add, 0 to change, 0 to destroy.
```

Créer le cluster :

```powershell
tofu apply
```

Confirmer en saisissant `yes`.

Résultat obtenu :

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
```

Vérifier les nodes :

```powershell
kubectl get nodes
```

Résultat obtenu :

```text
NAME                     STATUS   ROLES           VERSION
velocite-control-plane   Ready    control-plane   v1.36.4
velocite-worker          Ready    <none>          v1.36.4
```

Vérifier l'idempotence :

```powershell
tofu plan
```

Résultat obtenu :

```text
No changes. Your infrastructure matches the configuration.
```

Afficher les sorties :

```powershell
tofu output
```

Le contexte Kubernetes attendu est `kind-velocite`.

### Étape 4 — Installer les outils partagés

Définir la phrase du state dans la session PowerShell :

```powershell
$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
```

Depuis le dossier `infra/00-cluster`, accéder à la couche 10 :

```powershell
cd ../10-outils
```

Initialiser OpenTofu :

```powershell
tofu init
```

Vérifier la configuration et le plan :

```powershell
tofu validate
tofu plan
```

Résultat obtenu lors du premier déploiement :

```text
Plan: 11 to add, 0 to change, 0 to destroy.
```

Déployer les outils :

```powershell
tofu apply
```

Confirmer en saisissant `yes`.

Résultat obtenu :

```text
Apply complete! Resources: 11 added, 0 changed, 0 destroyed.
```

Les outils installés comprennent :

- Argo Workflows : orchestration des workflows.
- Prometheus : collecte des métriques.
- Grafana : visualisation des métriques.
- Loki : centralisation des logs.
- Alloy : collecte des logs.
- Metrics Server : métriques CPU et mémoire.

### Étape 5 — Vérifier les pods Kubernetes

Exécuter :

```powershell
kubectl get pods -A
```

Résultat constaté : tous les pods étaient en état
`Running`, avec tous leurs conteneurs prêts et
aucun redémarrage.

Les namespaces `argo` et `observabilite` contiennent
les outils partagés.

### Étape 6 — Vérifier l'idempotence de la couche 10

Depuis `infra/10-outils` :

```powershell
tofu plan
```

Résultat obtenu :

```text
No changes. Your infrastructure matches the configuration.
```

Les couches 00 et 10 sont désormais déployées et
conformes aux fichiers OpenTofu.

### Étape 7 — Déployer les environnements

À compléter lors de l'atelier suivant avec
la couche `infra/20-env`.

R-La couche `infra/20-env` permet de créer un environnement Kubernetes isolé et sécurisé pour VéloCité.

Elle utilise deux modules OpenTofu :

- `espace` : création du namespace, ResourceQuota, LimitRange et NetworkPolicy.
- `secrets` : génération des mots de passe, jetons, certificats TLS et Secrets Kubernetes.

**1. Préparer le déploiement**

Depuis la racine du dépôt :

```powershell
cd ./infra/20-env
```

Définir la phrase de chiffrement du state, en utilisant la même phrase que lors du déploiement de la couche 10 :

```powershell
$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
```

Initialiser et valider la configuration :

```powershell
tofu init
tofu fmt -recursive
tofu validate
```

Résultat attendu :

```text
Success! The configuration is valid.
```

**2. Sélectionner le workspace DEV**

```powershell
tofu workspace select -or-create dev
```

Le workspace permet de séparer les états des différents environnements.

**3. Vérifier le plan de déploiement**

```powershell
tofu plan -var-file envs/dev.tfvars
```

Résultat obtenu lors du premier déploiement :

```text
Plan: 45 to add, 0 to change, 0 to destroy.
```

**4. Déployer les ressources**

```powershell
tofu apply -var-file envs/dev.tfvars
```

Confirmer en saisissant `yes`.

Résultat obtenu :

```text
Apply complete! Resources: 45 added, 0 changed, 0 destroyed.
```

Le namespace créé est `velocite-dev`.

**5. Vérifier le namespace et ses protections**

```powershell
kubectl get namespace velocite-dev --show-labels
```

Résultat constaté : le namespace est `Active` et possède les labels suivants :

- `velocite.fr/env=dev`
- `pod-security.kubernetes.io/enforce=restricted`
- `pod-security.kubernetes.io/warn=restricted`

Vérifier les quotas, les limites et les politiques réseau :

```powershell
kubectl -n velocite-dev get quota,limits,netpol
```

Ressources créées :

- ResourceQuota `plafonds` : 2 CPU demandés, 4 Gi de mémoire limitée, 10 Gi de stockage demandé, 6 PVC et 30 pods maximum.
- LimitRange `defauts` : valeurs CPU et mémoire par défaut pour les conteneurs.
- NetworkPolicy `tout-refuser` : refus des communications entrantes et sortantes.
- NetworkPolicy `autoriser-dns` : autorisation des requêtes DNS sortantes vers les pods DNS de `kube-system`, sur les ports TCP et UDP 53.

L'application effective des NetworkPolicy dépend du plugin réseau du cluster.

**6. Vérifier les Secrets Kubernetes**

```powershell
kubectl -n velocite-dev describe secret velocite-db
kubectl -n velocite-dev describe secret velocite-app
```

Résultats obtenus :

- `velocite-db` : 9 clés.
- `velocite-app` : 8 clés.

Les commandes `describe secret` permettent de contrôler les noms et tailles des clés sans afficher leurs valeurs.

**7. Tester Pod Security Admission**

Exécuter :

```powershell
kubectl -n velocite-dev run essai --image=mirror.gcr.io/library/busybox:1.37 --restart=Never -- sleep 5
```

Résultat obtenu :

```text
Error from server (Forbidden): pods "essai" is forbidden: violates PodSecurity "restricted:latest"
```

Le pod est refusé car il ne respecte pas les exigences de sécurité : interdiction de l'élévation des privilèges, suppression des capacités Linux supplémentaires, exécution sans root et profil seccomp obligatoire.

Ce refus confirme que Pod Security Admission applique la politique `restricted`.

**8. Vérifier l'idempotence**

Depuis `infra/20-env` :

```powershell
tofu plan -var-file envs/dev.tfvars
```

Résultat obtenu :

```text
No changes. Your infrastructure matches the configuration.
```

L'environnement DEV est déployé et conforme à la configuration OpenTofu.

## 5. Accéder à la plateforme
### Déploiement Kubernetes – Atelier 5

Le déploiement est réalisé sur le cluster Kubernetes local `kind-velocite`, dans le namespace `velocite-dev`.

**1. Charger les images Docker dans kind**

Depuis la racine du dépôt :

```powershell
./scripts/charger-images.ps1
```

Les 9 images Docker de VéloCité doivent être disponibles dans le cluster.

**2. Générer les manifestes Kubernetes**

Les ressources communes sont définies dans `deploy/base/` et les paramètres de développement dans `deploy/overlays/dev/`.

L'environnement DEV configure notamment :
- Nginx avec le NodePort `30443` ;
- l'API avec la variable `VELOCITE_ENV=dev` ;
- les NetworkPolicies qui limitent les communications entre services.

```powershell
kubectl kustomize ./deploy/overlays/dev > rendu-dev.yaml
```

**3. Déployer la plateforme**

```powershell
kubectl apply -k ./deploy/overlays/dev
```

**4. Vérifier le démarrage des services**

```powershell
kubectl -n velocite-dev get pods
```

Les pods `api`, `garage`, `ingest`, `loadgen`, `nginx`, `postgres` et `redis` doivent afficher `1/1 Running`.

Le Job `initialisation` doit afficher `Completed`.

Lors de notre déploiement, tous les composants ont démarré sans redémarrage.

**5. Accéder à la plateforme et vérifier son fonctionnement**

Le frontal HTTPS est accessible à l'adresse :

`https://localhost:8443`

Exécuter les tests de fumée :

```powershell
./scripts/smoke.ps1 -Env dev
```

Résultat obtenu : **12 contrôles réussis sur 12**, notamment :

- HTTPS et validation du certificat TLS ;
- refus de TLS 1.1 ;
- identification de l'environnement DEV ;
- authentification et autorisations selon les rôles ;
- disponibilité des pods ;
- application de Pod Security `restricted` ;
- absence de conteneurs exécutés en root ;
- protection de PostgreSQL par NetworkPolicy.

Le script affiche :

```text
Tous les contrôles sont passés.
```

**6. Vérifier l'idempotence**

```powershell
kubectl diff -k ./deploy/overlays/dev
$LASTEXITCODE
```

Résultat obtenu : `0`, ce qui signifie qu'aucune différence n'a été détectée entre les manifestes et les ressources déployées.
## 6. Tout détruire

Attention : cette opération supprime le cluster Kubernetes, les environnements DEV et PROD ainsi que leurs volumes persistants locaux.

Avant le démontage, sauvegarder les bases PostgreSQL si les environnements existent :

```powershell
./scripts/sauvegarder.ps1 -Env dev
./scripts/sauvegarder.ps1 -Env prod
```

Vérifier que les fichiers SQL sont présents dans le dossier `sauvegardes/`. Ces sauvegardes couvrent PostgreSQL et non l'ensemble des données persistantes de la plateforme.

Depuis la racine du dépôt, définir la phrase du state si nécessaire :

```powershell
$env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
```

Détruire l'infrastructure en une commande :

```powershell
./scripts/down.ps1
```

Confirmer la destruction en saisissant `oui`.

Le script détruit le cluster Kind avec OpenTofu et nettoie les états locaux des couches dépendantes.

Vérifier la destruction :

```powershell
kind get clusters
```

Le cluster `velocite` ne doit plus apparaître.

Pour reconstruire la plateforme :

```powershell
./scripts/up.ps1 -Env dev
```
## 7. Quand ça bloque

| Symptôme | Cause probable | Que faire |
|---|---|---|
| | | |

# Runbook d'exploitation de VéloCité

A FAIRE : la section Retour arrière le mercredi (atelier 6), la section
Reprise du bilan le jeudi (atelier 7), une section par alerte le jeudi
après-midi (atelier 8). Relu par un autre binôme le vendredi.

Chaque section suit le même ordre :

1. **Ce qu'on voit** : le symptôme, ou l'alerte.
2. **Vérifier** : les commandes qui confirment ou infirment, avec le
   résultat attendu.
3. **Agir** : le geste, et seulement après avoir vérifié.
4. **Confirmer** : la preuve que c'est réglé.

Les alertes renvoient ici par leur annotation `runbook` : chaque section
porte une ancre explicite, sans accent, que GitHub ne modifie pas.

---

<a id="service-indisponible"></a>
## Service indisponible

### 1. Ce qu'on voit

L'alerte `VelociteSansReplicaPret` se déclenche lorsqu'un déploiement surveillé (`api`, `ingest` ou `nginx`) ne possède plus aucun réplica disponible pendant au moins 2 minutes.

Le service concerné peut devenir inaccessible et les requêtes des utilisateurs peuvent échouer.

### 2. Vérifier

Identifier les pods et leur état :

```powershell
kubectl -n velocite-dev get pods
```

Vérifier les déploiements :

```powershell
kubectl -n velocite-dev get deployments
```

Examiner le déploiement concerné, par exemple l'API :

```powershell
kubectl -n velocite-dev describe deployment api
```

Consulter les logs :

```powershell
kubectl -n velocite-dev logs deploy/api --tail=100
```

Dans Prometheus, consulter l'alerte `VelociteSansReplicaPret` pour identifier le namespace et le déploiement concernés.

### 3. Agir

Identifier la cause de l'indisponibilité : erreur applicative, configuration incorrecte, manque de ressources ou problème de démarrage.

Corriger la configuration ou le code dans le dépôt Git, puis redéployer en suivant la procédure prévue pour l'environnement.

Si l'incident fait suite à une mise à jour, consulter la section **Retour arrière** du RUNBOOK.

Ne pas modifier directement les ressources Kubernetes de manière permanente : conserver les manifestes versionnés comme source de vérité.

### 4. Confirmer

Vérifier que les pods sont de nouveau prêts :

```powershell
kubectl -n velocite-dev get pods
```

Vérifier que le déploiement est disponible :

```powershell
kubectl -n velocite-dev rollout status deployment/api
```

Dans Prometheus, confirmer que l'alerte `VelociteSansReplicaPret` est revenue à l'état `inactive`.

Dans Grafana, vérifier que le panneau **Pods prêts** affiche à nouveau les réplicas attendus.

Pour PROD, remplacer `velocite-dev` par `velocite-prod` dans les commandes.

---

<a id="retour-arriere"></a>
## Retour arrière (une mise à jour qui casse)

### 1. Ce qu'on voit

Lors du déploiement de l'API VéloCité 2.2.0 en DEV, le nouveau pod reste en `CrashLoopBackOff` et le déploiement dépasse son délai (`ProgressDeadlineExceeded`).

L'ancienne version de l'API reste disponible grâce à la stratégie `RollingUpdate`.

### 2. Vérifier

Identifier les pods et l'état du déploiement :

```powershell
kubectl -n velocite-dev get pods
kubectl -n velocite-dev describe deployment api
```

Consulter les logs du conteneur en échec :

```powershell
kubectl -n velocite-dev logs <nom-du-pod> --previous
```

Lors de l'incident rencontré, le message était :

```text
level=error service=api event=config_invalide manquant=TRIPS_CACHE_TTL
```

Le fichier `app/CHANGELOG.md` confirme que cette variable est obligatoire depuis la version 2.2.0, avec une valeur conseillée de 60 secondes.

### 3. Agir

**Correction privilégiée :** modifier la configuration déclarative dans Git.

Dans `deploy/overlays/dev/api-env.yaml`, ajouter :

```yaml
- name: TRIPS_CACHE_TTL
  value: "60"
```

Puis appliquer :

```powershell
kubectl apply -k .\deploy\overlays\dev
```

Pour un véritable retour arrière, si la nouvelle version ne peut pas être corrigée rapidement, remettre `newTag: 2.1.0` dans `deploy/overlays/dev/kustomization.yaml`, puis appliquer à nouveau l'overlay.

En PROD, utiliser les fichiers de `deploy/overlays/prod/` et le namespace `velocite-prod`.

Ne pas utiliser `kubectl edit` ou `kubectl set image` comme correction permanente : Git doit rester la source de vérité.

### 4. Confirmer

Vérifier le déploiement :

```powershell
kubectl -n velocite-dev rollout status deployment/api --timeout=120s
kubectl -n velocite-dev get pods
```

Exécuter les tests :

```powershell
.\scripts\smoke.ps1 -Env dev
```

Vérifier l'absence de dérive :

```powershell
kubectl diff -k .\deploy\overlays\dev
$LASTEXITCODE
```

Résultat attendu : tous les tests réussissent et `kubectl diff` retourne `0`.

Pour PROD, remplacer `dev` par `prod` dans les commandes et exécuter `.\scripts\smoke.ps1 -Env prod`.

---

<a id="reprise-du-bilan"></a>
## Reprise du bilan quotidien

### 1. Ce qu'on voit

Le bilan quotidien VéloCité échoue ou ne se termine pas correctement.

Une des étapes du workflow (`extract`, `check`, `aggregate` ou `publish`) peut être en échec. Le workflow peut également dépasser sa durée maximale de 30 minutes.

### 2. Vérifier

Lister les dernières exécutions :

```powershell
argo -n velocite-dev list
```

Consulter le détail de la dernière exécution :

```powershell
argo -n velocite-dev get '@latest'
```

Examiner les logs :

```powershell
argo -n velocite-dev logs '@latest'
```

Vérifier la planification quotidienne :

```powershell
argo -n velocite-dev cron get bilan-quotidien
```

Résultat attendu : les étapes `extract`, `check`, `aggregate` et `publish` sont terminées avec succès et le workflow affiche `Succeeded`.

En cas d'échec temporaire avec le code de sortie `75`, vérifier les tentatives automatiques de relance.

### 3. Agir

Identifier d'abord la cause de l'échec à partir des logs et corriger le problème avant toute nouvelle exécution.

Le WorkflowTemplate prévoit jusqu'à trois relances sur le code de sortie `75`, avec un délai progressif entre les tentatives.

Après correction, relancer manuellement le bilan pour la date concernée :

```powershell
argo -n velocite-dev submit --from workflowtemplate/bilan-quotidien -p date=2026-03-12 --watch
```

Remplacer `2026-03-12` par la date du bilan à reprendre.

Ne pas modifier directement les ressources Kubernetes : conserver les fichiers YAML du dépôt Git comme source de vérité.

### 4. Confirmer

Vérifier que le workflow s'est terminé correctement :

```powershell
argo -n velocite-dev get '@latest'
```

Résultat attendu : statut `Succeeded`, avec les quatre étapes du DAG réussies et l'étape de sortie `signaler` exécutée.

Vérifier ensuite l'absence de doublons dans les données :

```powershell
.\scripts\compter-bilan.ps1
```

Pour la date de test `2026-03-12`, le résultat attendu est de 33 lignes, même après plusieurs exécutions.

Enfin, vérifier que le CronWorkflow est toujours actif :

```powershell
argo -n velocite-dev cron list
```

Résultat attendu : `bilan-quotidien` est présent, avec `SUSPENDED` à `false` et une planification quotidienne à 2 h 30, heure de Paris.

---

<a id="slo-client-temoin"></a>
## SLO du client témoin

### 1. Ce qu'on voit

L'alerte `VelociteSLOTauxErreur` se déclenche lorsque le taux d'erreur du client témoin dépasse 1 % pendant 5 minutes.

L'objectif de disponibilité est de **99 % de requêtes réussies**. Les réponses HTTP `5xx` et les requêtes dont le code est `erreur` sont considérées comme des échecs.

### 2. Vérifier

Contrôler les pods de l'environnement :

```powershell
kubectl -n velocite-dev get pods
```

Vérifier les déploiements :

```powershell
kubectl -n velocite-dev get deployments
```

Consulter les logs de l'API :

```powershell
kubectl -n velocite-dev logs deploy/api --tail=100
```

Dans Grafana, ouvrir le tableau de bord **VéloCité - exploitation** et consulter le panneau **Disponibilité du client témoin par route**.

Identifier les routes dont la disponibilité est inférieure à 99 %.

### 3. Agir

Identifier la cause des erreurs : pod indisponible, problème applicatif, mauvaise configuration ou échec de connexion.

Corriger le problème dans les fichiers du dépôt Git, puis appliquer la procédure de déploiement prévue pour l'environnement concerné.

En cas de problème lié à une nouvelle version, utiliser la procédure de retour arrière du RUNBOOK.

### 4. Confirmer

Vérifier que les pods sont prêts :

```powershell
kubectl -n velocite-dev get pods
```

Dans Grafana, confirmer que la disponibilité revient à au moins 99 % sur les routes concernées.

Dans Prometheus, vérifier que l'alerte `VelociteSLOTauxErreur` est revenue à l'état `inactive`.

---

<a id="extraction-datascientist"></a>
## Extraction importante de données par le Data Scientist

### 1. Ce qu'on voit

L'alerte `ExtractionDataScientist` se déclenche lorsque le rôle `datascientist` exporte plus de **1 000 lignes en 5 minutes**, avec une condition maintenue pendant 1 minute.

Cette alerte permet de détecter un volume d'extraction inhabituellement élevé. Elle ne signifie pas automatiquement qu'une opération malveillante a eu lieu.

### 2. Vérifier

Contrôler les pods de l'API :

```powershell
kubectl -n velocite-dev get pods
```

Consulter les derniers logs de l'API :

```powershell
kubectl -n velocite-dev logs deploy/api --tail=100
```

Dans Prometheus, examiner la métrique :

```promql
increase(velocite_rows_exported_total{role="datascientist"}[5m])
```

Vérifier si l'extraction correspond à une opération attendue et autorisée.

### 3. Agir

Si l'extraction est légitime, documenter son contexte et vérifier que le seuil d'alerte est adapté aux usages normaux.

Si l'extraction est inattendue, examiner les accès et les opérations associées au rôle `datascientist`.

En cas de suspicion d'accès non autorisé, prévenir le responsable concerné et appliquer les procédures de sécurité de l'organisation.

Ne pas supprimer les données ni interrompre les services sans avoir évalué les conséquences.

### 4. Confirmer

Vérifier dans Prometheus que le volume d'extraction est revenu sous le seuil défini.

Confirmer que l'alerte `ExtractionDataScientist` est revenue à l'état `inactive`.

Consigner la cause identifiée et les actions réalisées.

---

<a id="budget-erreur"></a>
## Budget d'erreur SLO

### Symptômes

L'alerte `BudgetErreurConsommeVite` se déclenche lorsque le taux d'échec du client témoin dépasse 14,4 % simultanément sur deux fenêtres : 5 minutes et 1 heure.

Le SLO de disponibilité est fixé à 99 %, ce qui correspond à un budget d'erreur de 1 %.

### Vérifications

1. Consulter Prometheus, dans l'onglet **Alerts**, pour identifier les routes et les environnements concernés.
2. Examiner les métriques `velocite:echecs_client:ratio_rate5m` et `velocite:echecs_client:ratio_rate1h`.
3. Vérifier les pods et les déploiements Kubernetes :

```powershell
kubectl -n velocite-dev get pods
kubectl -n velocite-dev get deployments
kubectl -n velocite-dev describe deployment/api
kubectl -n velocite-dev logs deployment/api --tail=100
```

### Actions correctives

Si l'API a été arrêtée volontairement pendant le test, restaurer une réplique :

```powershell
kubectl -n velocite-dev scale deployment/api --replicas=1
kubectl -n velocite-dev rollout status deployment/api
kubectl -n velocite-dev get deployment api
```

Pour un incident réel, identifier la cause avant de choisir l'action corrective.

### Vérification du rétablissement

- Le déploiement `api` doit afficher `1/1 READY`.
- Les requêtes du client témoin doivent recommencer à réussir.
- L'alerte `BudgetErreurConsommeVite` doit revenir à l'état `Inactive`.

### Compte rendu de la simulation — 23 octobre 2026

- **Environnement :** `velocite-dev`.
- **Incident simulé :** arrêt de l'API avec `replicas=0`.
- **Début :** 10:57:31.
- **Détection :** alerte `BudgetErreurConsommeVite` observée en état `Firing`. Heure exacte non relevée.
- **Restauration :** vers 11:26, avec `replicas=1`.
- **Durée approximative de la panne :** 28 min 29 s.
- **Résultat :** API restaurée à `1/1`, puis alerte revenue à `Inactive`.
- **Temps de détection et de résolution :** non calculables précisément, faute d'horodatage des transitions.

**Conclusion :** la supervision a détecté la consommation excessive du budget d'erreur et l'alerte s'est résolue après le rétablissement du service.

---

<a id="restauration"></a>
## Restauration des données — Atelier 10

### 1. Ce qu'on voit

La base PostgreSQL a perdu ses données à la suite de la suppression du StatefulSet `postgres` et de son PVC. Il faut recréer la base et restaurer les données depuis une sauvegarde SQL.

### 2. Vérifier

Vérifier l'état du pod PostgreSQL :

```powershell
kubectl -n velocite-dev get pods
```

Attendre que PostgreSQL soit prêt :

```powershell
kubectl -n velocite-dev rollout status statefulset/postgres --timeout=300s
```

Après la recréation de la base, vérifier que les données du jour sont absentes :

```powershell
.\scripts\donnees-du-jour.ps1 -Verifier
```

### 3. Agir

Créer les données de référence :

```powershell
.\scripts\donnees-du-jour.ps1
```

Vérifier les données :

```powershell
.\scripts\donnees-du-jour.ps1 -Verifier
```

Créer la sauvegarde :

```powershell
.\scripts\sauvegarder.ps1 -Env dev
```

Noter le nom du fichier SQL créé dans `sauvegardes/`.

Simuler la panne et confirmer lorsque le script le demande :

```powershell
.\scripts\panne.ps1
```

Recréer les ressources de DEV :

```powershell
kubectl apply -k .\deploy\overlays\dev
kubectl -n velocite-dev rollout status statefulset/postgres --timeout=300s
```

Vérifier que les données sont absentes avant la restauration :

```powershell
.\scripts\donnees-du-jour.ps1 -Verifier
```

Restaurer la sauvegarde créée précédemment. Exemple avec le fichier utilisé pendant le test :

```powershell
.\scripts\restaurer.ps1 -Env dev -Fichier "sauvegardes/velocite-dev-20261023-151621.sql"
```

### 4. Confirmer

Vérifier les données restaurées :

```powershell
.\scripts\donnees-du-jour.ps1 -Verifier
```

Résultat attendu :

- Client : `Côté Livraisons (Mérignac)`
- Trajets : `250`
- Empreinte : `9b7904d63be2`

Lors du test du 23 octobre 2026, le temps de restauration seule (RTO) était de **1,37 seconde**. Le temps total, incluant la recréation de la base, n'a pas été mesuré précisément.

Avec une sauvegarde quotidienne, le RPO théorique peut atteindre **24 heures** : les données créées depuis la dernière sauvegarde risquent d'être perdues.

Lancer la validation finale de l'atelier :

```powershell
.\scripts\verifier.ps1 -Atelier 10
```

Résultat attendu : tous les contrôles de l'atelier réussissent.
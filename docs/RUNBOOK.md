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
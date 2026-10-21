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

La couche `infra/20-env` permet de créer des environnements Kubernetes isolés et sécurisés. Les paramètres propres à chaque environnement sont définis dans `infra/20-env/envs/dev.tfvars` et `infra/20-env/envs/prod.tfvars`.

| Variable | dev | prod | Rôle |
|---|---|---|---|
| `env` | `dev` | `prod` | Identifie l'environnement déployé |
| `namespace` | `velocite-dev` | `velocite-prod` | Namespace Kubernetes généré automatiquement à partir de `env` |
| `contexte_kubectl` | `kind-velocite` | `kind-velocite` | Contexte Kubernetes utilisé par défaut |
| `quota.cpu_demande` | `2` | `3` | Plafond des demandes CPU |
| `quota.memoire_limite` | `4Gi` | `6Gi` | Plafond des limites mémoire |
| `quota.stockage` | `10Gi` | `20Gi` | Plafond du stockage demandé |
| `quota.nb_pvc` | `6` | `6` | Nombre maximal de volumes persistants |
| `quota.nb_pods` | `30` | `40` | Nombre maximal de pods |
| `duree_certificats_h` | `2160` | `2160` | Durée de validité des certificats TLS des services : 90 jours par défaut |
| `phrase_etat` | Variable d'environnement | Variable d'environnement | Phrase de chiffrement du state, minimum 16 caractères |

Les paramètres spécifiques à chaque environnement sont modifiés dans les fichiers `.tfvars`. Les valeurs par défaut sont définies dans `infra/20-env/variables.tf`.

Chaque environnement utilise un workspace OpenTofu distinct (`dev` ou `prod`) afin de séparer les états et les ressources.

La phrase de chiffrement du state est fournie via la variable d'environnement `TF_VAR_phrase_etat`. Elle ne doit jamais être enregistrée dans le dépôt Git.

### Sécurité des environnements

Le module `espace` applique automatiquement les protections suivantes :

- **Pod Security Admission** : niveau `restricted`, avec les modes `enforce` et `warn`.
- **ResourceQuota** : plafonds CPU, mémoire, stockage, PVC et pods définis selon l'environnement.
- **LimitRange** : CPU demandé `50m`, CPU limité `500m`, mémoire demandée `64Mi` et mémoire limitée `256Mi` par défaut.
- **NetworkPolicy `tout-refuser`** : refus des communications entrantes et sortantes des pods.
- **NetworkPolicy `autoriser-dns`** : autorisation des requêtes DNS sortantes vers les pods DNS du namespace `kube-system`, sur le port 53 en TCP et UDP.

L'application effective des NetworkPolicy dépend du plugin réseau Kubernetes utilisé.

### Vérification de l'environnement DEV

Les ressources ont été déployées avec OpenTofu :

```powershell
cd ./infra/20-env
tofu workspace select dev
tofu plan -var-file envs/dev.tfvars
```

Résultat obtenu après déploiement :

```text
No changes. Your infrastructure matches the configuration.
```

Cette vérification confirme que l'infrastructure DEV est conforme à la configuration OpenTofu.

## Les secrets

| Secret Kubernetes | Clés | Lu par |
|---|---|---|
| | | |

## Les applications

| Paramètre | dev | prod | Où |
|---|---|---|---|
| | | | |

## Le bilan quotidien

## Les alertes

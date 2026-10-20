# Inventaire de la configuration de VéloCité v2

A FAIRE (atelier 1, en solo). Chaque section pose une question et donne la
commande qui y répond. Votre travail : lancer la commande, lire la sortie,
remplir le tableau, répondre à la question. Une ligne dont vous n'êtes pas
sûr va en section 6, Questions ouvertes : un doute écrit vaut mieux qu'une
ligne inventée.

Toutes les commandes se lancent depuis le dossier `app`, VéloCité démarrée.
Sous Windows, dans PowerShell ; sous macOS et Linux, dans le Terminal (`jq`
doit être installé : `jq --version`).

Avant la section 1, une seule fois par terminal (Windows) :

```powershell
$c = docker compose --profile "*" config --format json | ConvertFrom-Json
```

`--profile "*"` compte aussi les services rangés dans un profil (`batch` et
`verif`), que `docker compose up` ne lance pas.

## 1. Les services

Combien de services ? Lesquels tournent en continu, lesquels s'exécutent une
fois et s'arrêtent (des jobs) ?

```
docker compose --profile "*" config --services
docker compose ps -a --format "table {{.Service}}\t{{.Status}}"
```

`Up` : un service qui tourne. `Exited (0)` : un job qui a fini sans erreur.
Les rôles sont dans `app/README.md`, section Les services. Les ports publiés
sur le poste :

```
docker compose ps --format "table {{.Service}}\t{{.Ports}}"
```
R=
| Service | Rôle | Service ou job ? | Ports publiés |
|---|---|---|---|
| api | Sert l'API HTTP aux clients et aux dashboards | Service | Aucun (interne) |
| garage | Stockage objet compatible S3 local | Service | Aucun (interne) |
| ingest | Réception en continu des flux télémétriques | Service | Aucun (interne) |
| init-stockage | Initialise les compartiments et clés sur Garage | Job | Aucun |
| loadgen | Générateur de trafic simulant l'usage des vélos | Service | Aucun |
| nginx | Point d'entrée reverse-proxy et terminaison TLS | Service | 127.0.0.1:8080, 127.0.0.1:8443 |
| postgres | Base de données relationnelle principale | Service | Aucun (interne) |
| redis | Cache mémoire rapide et limitation de débit | Service | Aucun (interne) |
| seed | Injection du jeu de données initial (stations, vélos) | Job | Aucun |
| batch | Traitements analytiques planifiés en masse | Job | Aucun |
| verif | Tests automatisés d'intégrité et de conformité | Job | Aucun |

Question : `batch` et `verif` n'apparaissent pas dans `docker compose ps`.
Pourquoi ?  R= Ils sont configurés avec des profils Compose (profiles). Par défaut, docker compose up ne démarre que les services sans profil. Les services batch et verif restent donc ignorés tant qu'on ne précise pas leur profil dans la commande (avec l'option --profile).

## 2. Les dépendances

Qui attend qui pour démarrer ?
 R=  
api attend postgres (service_healthy)
api attend redis (service_healthy)
api attend seed (service_completed_successfully)
ingest attend postgres (service_healthy)
init-stockage attend garage (service_started)
loadgen attend nginx (service_healthy)
nginx attend api (service_healthy)
nginx attend ingest (service_healthy)
seed attend init-stockage (service_completed_successfully)
seed attend postgres (service_healthy)

Windows :

```powershell
foreach ($s in $c.services.PSObject.Properties) {
  foreach ($d in $s.Value.depends_on.PSObject.Properties) {
    "{0} attend {1} ({2})" -f $s.Name, $d.Name, $d.Value.condition } }
```

macOS et Linux :

```bash
docker compose --profile "*" config --format json | jq -r '.services | to_entries[]
  | .key as $s | (.value.depends_on // {}) | to_entries[]
  | "\($s) attend \(.key) (\(.value.condition))"'
```

Collez la sortie ici, puis répondez : dans quel ordre les services
démarrent-ils ? Les trois conditions (`service_started`, `service_healthy`,
`service_completed_successfully`) sont expliquées sur la slide 11.
R=
postgres, redis et garage démarrent en premier en parallèle (aucune dépendance).

init-stockage prépare les compartiments dès que garage est lancé, puis s'arrête.

seed injecte les données dès que postgres est prêt et qu'init-stockage est terminé, puis s'arrête.

ingest et api démarrent une fois les bases et le seed prêts.

nginx démarre une fois que l'API et l'ingest répondent.

loadgen démarre en dernier, une fois nginx disponible.


## 3. La configuration qui n'est pas secrète

Quels réglages chaque service reçoit-il en clair ?

Windows :

```powershell
foreach ($s in $c.services.PSObject.Properties) {
  foreach ($e in $s.Value.environment.PSObject.Properties) {
    if ($e.Name -notlike "*_FILE") { "{0}  {1}={2}" -f $s.Name, $e.Name, $e.Value } } }
```

macOS et Linux :

```bash
docker compose --profile "*" config --format json | jq -r '.services | to_entries[]
  | .key as $s | (.value.environment // {}) | to_entries[]
  | select(.key | endswith("_FILE") | not) | "\($s)  \(.key)=\(.value)"'
```
R=
Paramètre | Service | Valeur locale | Change entre dev et prod ? |
 |---|---|---|

| S3_ENDPOINT | api, batch, seed | http://garage:3900 | Oui (pointera vers le service S3 cloud managé type AWS S3 ou Azure Blob) |
| VELOCITE_ENV | api | local | Oui (devient `production`) |
| GARAGE_ADMIN_URL | init-stockage | http://garage:3903 | Oui (adresse d'administration du stockage cloud) |
| EXFIL_INTERVAL | loadgen | 20m | Oui (désactivé ou fréquence de test ajustée) |
| FRONTAL_CA_PATH | loadgen | /run/secrets/ca.crt | Oui (autorité de certification publique reconnue) |
| FRONTAL_URL | loadgen | https://nginx:8443 | Oui (nom de domaine public officiel HTTPS) |
| POSTGRES_DB | postgres | velocite | Non (le nom de la base applicative reste identique) |
| POSTGRES_USER | postgres | postgres | Oui (compte administrateur applicatif dédié et restreint) |
| DATASETS_DIR | seed | /datasets | Non (chemin interne au conteneur de données) |


## 4. Les secrets

Combien de fichiers de secrets le script a-t-il générés, et combien Compose
en déclare-t-il ?

R= Le script a généré 35 fichiers de secrets, alors que Compose en déclare 34.

Windows :

```powershell
(Get-ChildItem ./secrets).Count
$c.secrets.PSObject.Properties.Name.Count
```

macOS et Linux :

```bash
ls secrets | wc -l
docker compose --profile "*" config --format json | jq -r '.secrets | keys[]' | wc -l
```

Qui lit quoi :

Windows :

```powershell
foreach ($s in $c.services.PSObject.Properties) {
  "{0}: {1}" -f $s.Name, ($s.Value.secrets.source -join " ") }
```

macOS et Linux :

```bash
docker compose --profile "*" config --format json | jq -r '.services | to_entries[]
  | "\(.key): \([.value.secrets[]?.source] | join(" "))"'
```

Rangez les secrets par famille (mots de passe, adresses de connexion, tokens,
clés S3, certificats) :
R=

| Famille | Fichiers | Lus par |
|---|---|---|---|

| **Mots de passe** | `admin_password`, `analyst_password`,`datasci_password`, `postgres_password`, `service_password`, `support_password` | `postgres`, `seed` |
| **Adresses de connexion** | `database_url_api`, `database_url_batch`, `database_url_ingest`, `database_url_seed`, `redis_url_api` | `api`, `batch`, `ingest`, `seed` |
| **Tokens** | `garage_admin_token`, `garage_metrics_token`, `garage_rpc_secret`, `ingest_device_key`, `jwt_secret`, `pseudo_key`, `redis_sonde` | `garage`, `ingest`, `api`, `redis` |
| **Clés S3** | `s3_api_key_id`, `s3_api_secret`, `s3_batch_key_id`, `s3_batch_secret`, `s3_seed_key_id`, `s3_seed_secret` | `api`, `batch`, `init-stockage` |
| **Certificats** | `ca.crt`, `nginx.crt`, `nginx.key`, `postgres.crt`, `postgres.key`, `redis_users.acl`, `pg_svc_api`, `pg_svc_batch`, `pg_svc_ingest`, `pg_svc_seed` | `nginx`, `postgres`, `redis`, `loadgen`, `api`, `ingest` |

Questions :

- Certains secrets en contiennent un autre (ouvrez `secrets/database_url_api`
  et comparez avec `secrets/pg_svc_api`). Lesquels ? Que se passe-t-il si
  l'on change l'un sans l'autre ? 
      R= Si l'on modifie le mot de passe dans pg_svc_* sans mettre à jour l'URL database_url_*, le service ne peut plus se connecter à la base : il envoie l'ancien mot de passe et l'accès est rejeté (password authentication failed).

      R= - Certains secrets en contiennent un autre :
  - `database_url_api` contient le mot de passe stocké dans `pg_svc_api`.
  - De même, `database_url_ingest`, `database_url_seed` et `database_url_batch` contiennent respectivement les mots de passe de `pg_svc_ingest`, `pg_svc_seed` et `pg_svc_batch`.

- Un fichier est généré mais déclaré nulle part. Lequel, et pourquoi
  n'est-ce pas une erreur ? Pour le trouver : 
  R=  le redis_api, Ce n’est pas un oubli : il sert juste d'ingrédient au script de départ pour fabriquer le grand fichier de droits d'accès (redis_users.acl). Comme Docker donne déjà ce fichier complet à Redis, il n'a pas besoin de lui donner le mot de passe tout seul à côté.

Windows :

```powershell
Compare-Object (Get-ChildItem ./secrets).Name $c.secrets.PSObject.Properties.Name
```

macOS et Linux :

```bash
comm -23 <(ls secrets | sort) <(docker compose --profile "*" config --format json | jq -r '.secrets | keys[]' | sort)
```

Indice : cherchez son nom dans `services/init/init.py`.

## 5. Ce qui change d'un environnement à l'autre

À partir des sections 3 et 4 et de la slide 13 : qu'est-ce qui devra avoir une
valeur différente en dev et en prod ? Une ligne par élément.
R=

L'environnement (VELOCITE_ENV) : il est réglé sur local sur ma machine, il passera à production sur le vrai serveur.

Le stockage des fichiers (S3_ENDPOINT) : j'utilise un conteneur local (http://garage:3900), alors qu'en prod on utilisera un service cloud managé (comme AWS S3 ou Azure Blob).

L'adresse d'accès (FRONTAL_URL) : je teste sur https://nginx:8443, mais en ligne ce sera le vrai nom de domaine du site sur le port standard sécurisé (443).

Les certificats de sécurité : ce sont des faux certificats créés sur mon PC pour le TP, il faudra de vrais certificats officiels (ex. Let's Encrypt) en prod pour que les navigateurs fassent confiance au site.

Les mots de passe et secrets : ils sont stockés dans un dossier sur mon disque, alors qu'en prod ils viendront d'un coffre-fort sécurisé en ligne (comme Azure Key Vault ou HashiCorp Vault).

L'utilisateur de la base de données : j'utilise le compte administrateur complet (postgres), mais en prod chaque service aura son propre utilisateur avec des droits limités.

## 6. Questions ouvertes
R= Pourquoi le port de métriques Prometheus (9100/tcp) est-il présent sur plusieurs services sans être publié vers l'hôte en local ?

## 7. Ce que cet inventaire protège

R= Une phrase, sans aucun terme technique, pour quelqu'un qui ne fait pas
d'informatique.

R= Cet inventaire évite les fuites d'informations confidentielles et garantit que le service fonctionnera de manière fiable, sécurisée et sans interruption pour les usagers lors de sa mise en service.

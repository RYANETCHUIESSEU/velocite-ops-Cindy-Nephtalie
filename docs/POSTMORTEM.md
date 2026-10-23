# Postmortem — Incident VéloCité 2.3.0

**Date :** 16 octobre 2026
**Environnement :** Production (`velocite-prod`)
**Nature :** Indisponibilité de l'API après une livraison nocturne

## 1. Résumé

Le 16 octobre 2026, une nouvelle version de VéloCité a rendu l'application indisponible pendant 24 minutes, empêchant les utilisateurs d'accéder notamment aux stations et à leurs trajets. Le service a été rétabli en revenant à la version précédente, puis la nouvelle version a été remise en production après correction du problème de compatibilité avec la base de données.

## 2. Impact

Entre 02:05 et 02:29, l'ensemble des appels à l'API de production a échoué.

- **Durée d'indisponibilité :** 24 minutes.
- **Requêtes en échec :** 3 412, soit 100 % des appels pendant la panne.
- **Utilisateurs distincts touchés :** 287.
- **Signalements au support :** 4, dont le premier à 02:11.
- **SLO :** 99 % de requêtes réussies sur 30 jours.
- **Budget d'erreur mensuel :** 432 minutes d'indisponibilité totale.

**Calcul de la consommation du budget :**

24 ÷ 432 × 100 = **5,6 % du budget d'erreur mensuel**.

Ces 24 minutes ont donc consommé environ 5,6 % du budget d'erreur autorisé sur 30 jours. (Pièce 9)

## 3. Chronologie

Toutes les heures sont celles de Paris, le 16 octobre 2026.

| Heure | Événement | Source |
|---|---|---|
| 02:00:12 | Début du workflow de livraison de la version 2.3.0 | Pièce 1 |
| 02:03:58 | Application de la configuration de production | Pièce 1 |
| 02:04:31 | Deux pods API déclarés prêts | Pièce 1 |
| 02:04:33 | Workflow terminé avec succès | Pièce 1 |
| 02:05 | Premières erreurs HTTP 500 liées à la colonne `duree_s` absente | Pièce 5 |
| 02:11 | Premier signalement au support | Pièce 9 |
| 02:14:05 | Déclenchement de `BudgetErreurConsommeVite` et notification de l'astreinte | Pièce 7 |
| 02:16:10 | Alerte acquittée | Pièce 7 |
| 02:18 | Constat de 100 % d'erreurs HTTP 500 malgré des pods prêts | Pièce 8 |
| 02:21 | Incident qualifié de majeur | Pièce 8 |
| 02:22 | Information publiée aux utilisateurs | Pièces 8 et 10 |
| 02:23 | Décision de revenir à la version 2.2.1 | Pièce 8 |
| 02:24 | Lancement du retour arrière | Pièces 6 et 8 |
| 02:29 | Retour des réponses HTTP 200 et rétablissement du service | Pièce 8 |
| 02:33:20 | Résolution des alertes SLO | Pièce 7 |
| 02:45 | Mise à jour de la page de statut | Pièce 8 |
| 07:52 | Identification de la migration 0012 non exécutée | Pièce 8 |
| 09:40 | Exécution de la migration en production | Pièce 8 |
| 09:55 | Nouvelle livraison de la version 2.3.0, fonctionnelle | Pièces 6 et 8 |

## 4. Causes

L'analyse suit une chaîne de questions « Pourquoi ? » et porte sur les systèmes et les processus, sans attribuer la responsabilité de l'incident à une personne.

**Pourquoi les appels API échouaient-ils ?**
La version 2.3.0 utilisait la colonne `trajets.duree_s`, absente de la base de données de production. Les requêtes concernées renvoyaient des erreurs HTTP 500. (Pièces 3 et 5)

**Pourquoi cette colonne était-elle absente ?**
La migration `0012_trajets_duree`, nécessaire avant la mise en service, n'avait pas été exécutée. (Pièces 3 et 8)

**Pourquoi la livraison pouvait-elle se dérouler sans cette migration ?**
Le processus prévoyait une exécution manuelle des migrations, séparée du workflow nocturne. Celui-ci construisait, analysait et déployait les images sans étape de migration documentée. (Pièces 1 et 2)

**Pourquoi le déploiement a-t-il été considéré comme réussi malgré les erreurs ?**
La sonde de disponibilité interrogeait `/healthz`, qui renvoyait HTTP 200 dès que le serveur écoutait, même lorsque les routes métier renvoyaient HTTP 500. Le workflow a donc terminé avec succès et les pods ont été déclarés prêts. (Pièces 1, 4 et 5)

**Cause organisationnelle et technique de fond :** le processus de livraison ne garantissait pas l'application préalable des migrations requises et la vérification de disponibilité ne détectait pas l'incapacité de l'API à servir les requêtes métier. (Pièces 1 à 5)

## 5. Ce qui a bien marché

- L'alerte `BudgetErreurConsommeVite` a détecté l'incident et notifié l'astreinte à 02:14:05. (Pièce 7)
- L'équipe d'exploitation a identifié l'impact, qualifié l'incident de majeur et communiqué aux utilisateurs. (Pièces 8 et 10)
- Le retour arrière vers la version 2.2.1 a permis de rétablir le service à 02:29, sans attendre l'identification définitive de la cause. (Pièces 6 et 8)
- La migration nécessaire a ensuite été exécutée avant la nouvelle livraison réussie de la version 2.3.0. (Pièce 8)

## 6. Actions

Les actions suivantes sont **proposées** à la suite de l'analyse. Leurs responsables et échéances constituent un plan d'amélioration à valider par les équipes, et non des engagements déjà actés dans le dossier.

| Action préventive | Responsable proposé | Échéance proposée | Vérification |
|---|---|---|---|
| Ajouter un contrôle bloquant vérifiant que les migrations requises sont appliquées avant tout déploiement de production | Équipe API et exploitation | 26/10/2026 | Une livraison avec migration manquante échoue avant le déploiement |
| Faire évoluer la sonde de disponibilité pour vérifier une dépendance métier indispensable, sans se limiter à l'écoute HTTP | Équipe API | 27/10/2026 | Un test avec schéma SQL incompatible rend la sonde non prête |
| Ajouter un test de compatibilité entre la version applicative et le schéma de base dans la CI | Équipe API | 28/10/2026 | Le pipeline bloque une version utilisant une colonne absente |
| Tester automatiquement le retour arrière d'une livraison incompatible | Équipe exploitation | 29/10/2026 | Un exercice documenté confirme le retour à la version précédente |

Toutes les échéances proposées précèdent la prochaine livraison prévue le **30 octobre 2026 à 02:00**. (Pièce 9)

---

## Annexe A — Prompt donné à l'IA rédactrice

Tu es ingénieur SRE spécialisé dans l'exploitation de services Kubernetes et la gestion des incidents de production.

Tu dois rédiger un postmortem professionnel de l'incident VéloCité 2.3.0 à destination de l'équipe d'exploitation, de l'équipe API et des responsables techniques. Le document doit également être compréhensible par des lecteurs non techniques.

Le dossier d'incident complet, composé de dix pièces, est fourni à la suite de ce prompt. Utilise exclusivement ces pièces comme sources de vérité. N'invente aucune heure, aucun chiffre, aucune action réalisée ni aucune information absente du dossier.

Rédige le postmortem en Markdown, avec exactement les six sections suivantes, dans cet ordre :

1. Résumé
2. Impact
3. Chronologie
4. Causes
5. Ce qui a bien marché
6. Actions

Consignes :

- Le résumé doit contenir exactement deux phrases, accessibles à un lecteur non technique.
- Présente l'impact sur les utilisateurs, la durée de la panne, les requêtes échouées et la consommation du budget d'erreur. Montre le calcul de cette dernière.
- Construis une chronologie précise, ordonnée et horodatée, de la livraison initiale au retour définitif du service.
- Explique les causes sous forme d'une chaîne de « pourquoi ? », en distinguant la cause technique et les insuffisances des processus qui ont permis à l'incident d'atteindre les utilisateurs.
- Pour chaque maillon causal, cite le numéro de la pièce du dossier qui l'étaye.
- Adopte une approche sans coupable : ne désigne aucune personne comme responsable de l'incident et privilégie les rôles, les processus et les systèmes.
- Identifie au moins deux éléments qui ont bien fonctionné pendant la gestion de l'incident.
- Propose des actions préventives concrètes, vérifiables, avec une équipe responsable et une date d'échéance antérieure à la prochaine livraison prévue.
- Écarte les événements sans lien causal avec l'incident.
- Signale explicitement toute incertitude ou information non vérifiable au lieu de la présenter comme un fait.

Ne rédige pas les annexes. Elles seront ajoutées après vérification humaine.

Le dossier d'incident est collé à la suite du prompt initial ; il n'est pas reproduit dans cette annexe.

---

## Annexe B — Vérification et corrections de la réponse de l'IA

Le postmortem généré par l'IA a été confronté aux dix pièces du dossier d'incident VéloCité 2.3.0. Les vérifications suivantes portent sur les horaires, les chiffres, les causes techniques et l'approche sans coupable.

| N° | Affirmation vérifiée | Pièce justificative | Résultat et correction |
|---|---|---|---|
| 1 | La panne a duré 24 minutes, de 02:05 à 02:29. | Pièces 8 et 9 | **Confirmé.** Le calcul 02:29 − 02:05 donne 24 minutes. Aucune correction nécessaire. |
| 2 | 3 412 appels ont échoué pendant la panne. | Pièce 9 | **Confirmé.** Le dossier indique 3 412 appels en échec, soit 100 % des appels pendant cette période. Aucune correction nécessaire. |
| 3 | L'incident a touché 287 utilisateurs distincts et généré 4 signalements au support. | Pièce 9 | **Confirmé.** Ces deux valeurs figurent dans le dossier. Aucune correction nécessaire. |
| 4 | La panne a consommé 5,6 % du budget d'erreur mensuel. | Pièce 9 | **Confirmé.** Le budget mensuel est de 432 minutes. Calcul : 24 ÷ 432 × 100 = 5,555… %, soit 5,6 % après arrondissement au dixième. Aucune correction nécessaire. |
| 5 | Les erreurs HTTP 500 provenaient de l'absence de la colonne `duree_s`. | Pièces 3 et 5 | **Confirmé.** Le CHANGELOG précise que la version 2.3.0 utilise cette colonne et les logs indiquent qu'elle n'existe pas. Aucune correction nécessaire. |
| 6 | La migration `0012_trajets_duree` n'avait pas été appliquée avant la livraison. | Pièces 3 et 8 | **Confirmé.** Le dossier précise que cette migration était nécessaire et qu'elle n'avait pas été exécutée. Aucune correction nécessaire. |
| 7 | Les pods étaient déclarés prêts malgré les erreurs des routes métier. | Pièces 1, 4 et 5 | **Confirmé.** La sonde `/healthz` répondait HTTP 200 alors que les appels métier renvoyaient HTTP 500. Aucune correction nécessaire. |
| 8 | Le retour arrière a rétabli le service à 02:29. | Pièces 6 et 8 | **Confirmé.** Le retour arrière a été lancé à 02:24 et le service répondait à nouveau à 02:29. Aucune correction nécessaire. |
| 9 | La version 2.3.0 a été remise en production après la migration. | Pièces 6 et 8 | **Confirmé.** La migration a été exécutée à 09:40 et la relivraison a eu lieu à 09:55. Aucune correction nécessaire. |
| 10 | Le postmortem ne désigne aucune personne comme coupable. | Pièces 2, 3, 4, 5 et 8 ; relecture des six sections | **Confirmé après relecture.** Les causes sont présentées comme des insuffisances du processus de livraison et des contrôles techniques, sans attribuer la faute à une personne. Aucune correction nécessaire. |

### Bilan de la vérification

Les dix affirmations contrôlées sont cohérentes avec le dossier d'incident.

Le calcul du budget d'erreur a été vérifié indépendamment, les événements sans lien causal ont été exclus de la chronologie et les actions préventives sont présentées comme des propositions, non comme des décisions déjà prises.

**Corrections factuelles nécessaires après vérification :** aucune identifiée à ce stade. Le document reste soumis à une correction indépendante selon les onze critères de l'atelier.

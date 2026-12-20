# RTO et RPO de l'architecture

- **RTO** (Recovery Time Objective) : temps maximal pour remettre un service en route après un incident.
- **RPO** (Recovery Point Objective) : quantité maximale de données qu'on accepte de perdre, exprimée en durée.

L'architecture protège **les logs**, pas **le site** : il faut donc deux réponses distinctes.

## Ce que l'architecture apporte

| | Logs de l'ALB | Site web |
| --- | --- | --- |
| RPO | Délai de dépôt par l'ALB (lots d'environ 5 min) **+** délai de réplication (souvent quelques minutes, sans garantie en réplication standard) | Sans objet : page statique, aucune donnée à perdre |
| RTO (perte de la région Paris) | Quasi nul : la copie est déjà lisible en Irlande | Temps d'un redéploiement complet dans l'autre région + bascule DNS (à chronométrer) |
| RTO (perte d'une zone de Paris) | Aucun impact (S3 est régional) | Quasi nul : l'ALB envoie tout au serveur restant après l'échec du health check (2 échecs × 6 s) |

### Mesures réelles (Learner Lab, 20/12/2026)

| Mesure | Valeur |
| --- | --- |
| `apply` complet (26 ressources) | ≈ 3 min 30 (dont 2 min 33 pour l'ALB) |
| Dépôt des logs par l'ALB | lots horodatés 14 h 30 UTC, environ 5 min après le trafic |
| Réplication vers la région de secours | 1 fichier `COMPLETED` dès la première lecture, les 2 autres `PENDING` puis répliqués en quelques minutes |
| Copie identique | même `ETag`, même `VersionId`, même taille, chiffrée `AES256`, classe `ONEZONE_IA` |
| `destroy` complet | 26 ressources, dont ≈ 5 min 20 pour vider puis supprimer les buckets ; `state list` vide |

Le RTO du site (redéploiement dans l'autre région) se situe donc autour de 4 min de Terraform, plus la bascule DNS.

Les logs des requêtes servies juste avant une panne régionale peuvent être perdus : ceux qui n'ont pas encore été déposés par l'ALB, ou pas encore répliqués.

## Limites

- **Pas de délai garanti.** La réplication standard n'a pas d'engagement de délai. L'option S3 Replication Time Control (RTC), payante et non utilisée ici, s'engage sur 15 minutes. Le délai réel est mesuré pendant la démonstration, sans être présenté comme une garantie.
- **Objets existants non copiés.** Seuls les nouveaux objets sont répliqués ; la règle est donc active avant l'ALB (`depends_on`).
- **Un seul site.** Une seule région fait tourner l'application : le RTO du site dépend entièrement du redéploiement.
- **One Zone-IA.** La réplique est stockée dans une seule zone de la région de secours (choix de l'énoncé, moins cher) : elle supporte la perte de Paris, pas la perte simultanée de cette zone d'Irlande.

## Procédure de reprise du site (non automatisée)

1. Ne pas toucher aux buckets ni à leur state : la réplique est la preuve à conserver.
2. Déployer le service web seul dans l'autre région, avec un **state Terraform distinct** (autre dossier ou workspace), pour ne pas modifier les buckets existants.
3. Pointer le nom DNS public vers le nouvel ALB.
4. Chronométrer les étapes 2 et 3 lors d'un exercice : c'est le RTO réel du site.

## Pour un vrai plan de reprise

Une architecture « pilot light » ou « warm standby » réduirait le RTO du site : une image serveur prête et un ALB en veille dans la région de secours, avec bascule DNS automatique par Route 53 sur contrôle de santé.

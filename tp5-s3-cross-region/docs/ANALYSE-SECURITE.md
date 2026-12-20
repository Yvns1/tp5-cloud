# Fiche d'analyse de sécurité — TP 5, groupe 5

Résilience et réplication cross-région des logs S3 d'un Load Balancer. Chapitre 06 — Protection des données. Pilier DICT dominant : **Disponibilité**.

L'architecture sert d'abord la **Disponibilité** et la **Traçabilité** des logs. L'Intégrité et la Confidentialité sont renforcées sans être le but. Idée clé : la réplication protège **les logs**, pas **le site**.

## 1. Positionnement DICT

| Besoin | Niveau | Ce qui le porte dans le code | Limite |
| --- | --- | --- | --- |
| Disponibilité | Fort (logs) / moyen (site) | Copie des logs dans une 2e région (`replication.tf`) ; ALB et serveurs sur 2 zones | Site dans une seule région |
| Intégrité | Moyen | Versioning des 2 buckets ; suppressions non répliquées ; seul le service ELB écrit, et seulement sous `alb-logs/AWSLogs/<compte>/` | Pas d'Object Lock : un administrateur peut encore effacer des versions |
| Confidentialité | Moyen | SSE-S3, accès public bloqué, refus de toute requête sans TLS, propriétaire unique des objets | Site en HTTP (pas de certificat) ; clés gérées par AWS (pas de KMS : refusé par les access logs de l'ALB) |
| Traçabilité | Fort | Access logs de chaque requête ; copie hors région ; tags sur toutes les ressources | Pas de CloudTrail ni d'alerte dans ce TP |

## 2. Responsabilité partagée AWS

| AWS s'occupe de (sécurité **du** cloud) | Nous nous occupons de (sécurité **dans** le cloud) |
| --- | --- |
| Centres de données, matériel, réseau physique | Règles des groupes de sécurité, routage du VPC |
| Fonctionnement de S3, de la réplication et de l'ALB | Droits IAM, politiques de bucket, décision de répliquer |
| Chiffrement SSE-S3 une fois demandé | Le demander, bloquer l'accès public, exiger TLS |
| Hyperviseur des instances EC2 | Système de l'instance : mises à jour, Apache, agent SSM |
| Livraison des access logs | Les activer, les conserver, les exploiter |

## 3. Contrôles de sécurité

| Type | Contrôles dans le code |
| --- | --- |
| Préventif | SG des serveurs ouverts au seul SG de l'ALB ; aucun port 22 ; IMDSv2 obligatoire ; blocage public des buckets ; refus sans TLS ; rôles au moindre privilège (condition `aws:SourceAccount` + `aws:SourceArn` sur le rôle de réplication) |
| Détectif | Access logs de l'ALB (chaque requête : IP, chemin, code, durée) |
| Correctif | Réplique des logs dans une autre région ; infrastructure recréable par `terraform apply` |

Défense **locale** : IMDSv2, disque chiffré, SSM sans SSH. Défense **globale** : 2 zones pour le service, 2 régions pour les logs.

## 4. Exceptions assumées

| Écart | Raison |
| --- | --- |
| HTTP sans HTTPS | Pas de nom de domaine ni de certificat dans le cadre du TP ; aucune donnée sensible servie |
| Pas de WAF devant l'ALB | Coût et hors sujet |
| SSE-S3 et non SSE-KMS | Les access logs d'un ALB n'acceptent que SSE-S3 |
| Protection contre la suppression de l'ALB désactivée | Le sujet exige un `destroy` complet |
| Learner Lab : `LabRole` au lieu des rôles dédiés | Le lab interdit de créer des rôles IAM. `LabRole` a des droits bien plus larges que nécessaire : le moindre privilège n'est respecté qu'en mode compte classique (`learner_lab = false`), où le code crée un rôle limité au bucket source et au préfixe des logs |
| Learner Lab : `us-east-1` / `us-west-2` au lieu de Paris / Irlande | Seules régions ouvertes par le lab ; le principe (deux régions distantes) est inchangé |
| Learner Lab : buckets créés par le provider `awscc` | La SCP du lab refuse `s3:GetBucketObjectLockConfiguration`, que le provider `aws` relit toujours sur un bucket. `awscc` (API Cloud Control) crée le même bucket, avec les mêmes protections. Sans `force_destroy`, un provisioner vide les buckets au `destroy` (AWS CLI requis sur le poste) |
| Politique gérée `AmazonSSMManagedInstanceCore` | Recommandée par AWS pour SSM ; elle permet de lire les paramètres SSM du compte, acceptable sur un compte dédié au TP sans paramètre sensible |

## 5. Questions de compréhension

### Q1. Quel RTO apporte la réplication des logs seule ?

Aucun pour le site. Si Paris tombe, l'ALB et les deux serveurs tombent avec, et rien ne tourne en Irlande. Le RTO du site est le temps de redéployer l'application dans l'autre région avec Terraform, puis de basculer le DNS. Pour les logs, le RTO est quasi nul : la copie est déjà lisible en Irlande. Détail : [RTO-RPO.md](RTO-RPO.md).

### Q2. Pourquoi la Disponibilité plutôt que l'Intégrité ?

L'objectif est que les logs restent **accessibles** même si une région entière disparaît : c'est de la Disponibilité. L'Intégrité demanderait de prouver qu'aucun log n'a été modifié, ce qui exigerait Object Lock ou une empreinte signée, absents ici. Le versioning et la non-réplication des suppressions aident l'Intégrité sans la garantir.

### Q3. Axes du cours pour la disponibilité : lesquels sont couverts ?

| Axe | Couvert | Comment, ou ce qui manque |
| --- | --- | --- |
| Réseau | En partie | ALB et serveurs sur 2 zones ; une seule région |
| Sauvegarde | Oui, pour les logs | Versioning + copie dans une autre région ; rien pour les serveurs (pas d'AMI ni de snapshot) |
| Accès | Oui | SSM sans SSH, IMDSv2, SG fermés, moindre privilège, TLS exigé sur S3 |

Non couvert : la mise à l'échelle (pas d'Auto Scaling Group, 2 serveurs fixes).

### Q4. Répliquer des logs suffit-il à la résilience du service ?

Non : on sauve la trace de ce qui s'est passé, pas la capacité à servir les clients. Une vraie reprise d'activité (DR) demanderait :

- l'application prête dans la seconde région (image du serveur, Terraform testé sur cette région, voire un ALB en veille) ;
- une bascule DNS automatique (Route 53 avec contrôles de santé) ;
- la réplication des données métier (aucune ici : page statique) ;
- un exercice de reprise régulier et chronométré pour mesurer le RTO réel.

### Q5. En quoi la réplication sert-elle la Traçabilité ?

Si la région source est détruite ou compromise, la copie en Irlande reste. Un attaquant qui efface les logs à Paris pour masquer ses traces ne touche pas la réplique : les suppressions ne sont pas répliquées et la réplique est un autre bucket, dans une autre région. Pour aller plus loin : placer la réplique dans un **compte AWS de sécurité séparé**, hors d'atteinte d'un administrateur compromis du compte principal, et activer Object Lock en mode conformité.

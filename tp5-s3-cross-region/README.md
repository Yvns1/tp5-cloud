# TP 5 — Réplication cross-région des access logs d'un ALB (Terraform)

Module **Sécurité dans le Cloud** (ESGI 5SRC), **groupe 5**. Reproduction intégrale en Terraform du TP « Using AWS S3 to Store ELB Access Logs » : un site web derrière un Application Load Balancer, dont les access logs sont stockés dans S3 puis **répliqués automatiquement dans une autre région**.

Pilier DICT dominant : **Disponibilité** (chapitre 06 — Protection des données). Analyse détaillée : [docs/ANALYSE-SECURITE.md](docs/ANALYSE-SECURITE.md) et [docs/RTO-RPO.md](docs/RTO-RPO.md).

## Architecture

```mermaid
flowchart LR
    V[Visiteur] -- HTTP 80 --> ALB
    subgraph Paris["eu-west-3 · Paris (région principale)"]
        ALB[Application Load Balancer<br/>2 zones]
        A[Serveur A<br/>Apache, zone a]
        B[Serveur B<br/>Apache, zone b]
        S3S[(Bucket logs source<br/>versioning · SSE-S3 · TLS)]
        ALB --> A
        ALB --> B
        ALB -. access logs ~5 min .-> S3S
    end
    subgraph Irlande["eu-west-1 · Irlande (secours)"]
        S3R[(Bucket réplique<br/>versioning · One Zone-IA)]
    end
    S3S == réplication CRR ==> S3R
```

- Les serveurs n'acceptent que le trafic venant de l'ALB ; aucun port SSH, accès par **SSM Session Manager**.
- Seuls les **logs** sont répliqués : si Paris tombe, les logs restent lisibles en Irlande, mais le site est arrêté (voir [RTO/RPO](docs/RTO-RPO.md)).

## Correspondance étapes du TP ↔ Terraform

| Tâche du TP | Fichier | Ressources | Écart avec l'énoncé |
| --- | --- | --- | --- |
| 0. Région (groupes 4 à 7 : Paris) | `01-providers.tf`, `08-conf.auto.tfvars` | providers `aws` / `awscc` (région principale), `aws.replica` / `awscc.replica` (secours) | Learner Lab : `us-east-1` → `us-west-2`, seules régions ouvertes ; compte classique : `eu-west-3` → `eu-west-1` |
| 1. Deux serveurs Apache A et B (AL2023, t3.micro, sans clé, rôle SSM) | `ec2.tf`, `userdata/bootstrap.sh`, `iam.tf` | `aws_instance.web["A"]`, `["B"]`, `aws_iam_role.ec2_ssm`, `aws_iam_instance_profile.ec2_ssm` | HTTP ouvert seulement depuis l'ALB (pas « Anywhere ») ; IMDSv2, disque chiffré ; rôle créé ici (`esgi_EC2_Role` n'existe que sur le compte de l'école) |
| 2. Target Group HTTP:80, health check `/index.html` (3 / 2, 6 s) | `alb.tf` | `aws_lb_target_group.web`, `aws_lb_target_group_attachment.web` | — |
| 3. ALB public, écoute HTTP:80 | `alb.tf`, `vpc.tf` | `aws_lb.web`, `aws_lb_listener.http`, `aws_security_group.alb` | VPC dédié avec 2 sous-réseaux publics (au lieu du VPC par défaut) |
| 4. Bucket des logs, versioning, politique pour le compte ELB | `s3-logs.tf` | `awscc_s3_bucket.logs` (versioning, chiffrement, blocage public) + `aws_s3_bucket_policy.logs` | Compte ELB lu par `data.aws_elb_service_account` ; écriture limitée au préfixe ; refus sans TLS |
| 5. Bucket réplique dans l'autre région, versioning | `s3-replica.tf` | `awscc_s3_bucket.replica` (provider `awscc.replica`) | Mêmes protections que la source |
| 6. Règle de réplication, rôle, classe One Zone-IA | `replication.tf`, `iam.tf` | `aws_s3_bucket_replication_configuration.logs`, `aws_iam_role.replication` | Filtre `alb-logs/` (le bucket ne contient que ça) pour un rôle au moindre privilège ; suppressions non répliquées |
| 7. Activer les access logs de l'ALB | `alb.tf` | bloc `access_logs` de `aws_lb.web` | Activés dès la création, après la réplication (`depends_on`) |
| 8. Tester l'ALB, voir les logs | `06-output.tf` | sortie `alb_url` | Boucle de requêtes au lieu du navigateur |
| 9. Voir la réplique | `06-output.tf` | sorties `logs_bucket`, `replica_bucket` | Vérification par `head-object` (`COMPLETED` / `REPLICA`) |
| 10. Tout détruire | tous | `terraform destroy` | un provisioner de destruction vide automatiquement les 2 buckets (toutes versions) avant leur suppression : rien à faire à la main |

## Organisation des fichiers

Structure du squelette du cours (`01` à `08`), puis un fichier par responsabilité :

```
tp5-s3-cross-region/
├── 01-providers.tf         providers aws et awscc : région principale + alias « replica »
├── 02-remote-state.tf      backend S3 commenté (state local pour le TP)
├── 03-variables.tf         régions, réseau, préfixe des logs (validé)
├── 04-locals.tf            tags, noms des buckets (numéro de compte + région)
├── 05-data.tf              compte, AMI AL2023 (paramètre public AWS), zones, compte ELB
├── 06-output.tf            URL de l'ALB, buckets, instances, rôle de réplication
├── 07-version.tf           Terraform >= 1.6.2, aws >= 5.0, < 5.59.0, awscc ~> 1.0
├── 08-conf.auto.tfvars     environnement et régions (aucun secret)
├── vpc.tf                  réseau
├── iam.tf                  rôle SSM des serveurs, rôle de réplication
├── ec2.tf                  serveurs A et B
├── userdata/bootstrap.sh   installation d'Apache
├── alb.tf                  ALB, Target Group, écoute
├── s3-logs.tf              bucket source
├── s3-replica.tf           bucket réplique
├── scripts/vider-bucket.ps1  vidage des buckets au destroy (AWS CLI)
├── replication.tf          règle de réplication
└── docs/                   analyse de sécurité, RTO/RPO
```

## Prérequis et deux modes de déploiement

Terraform ≥ 1.6.2 et AWS CLI v2. Identifiants dans le profil local (`aws configure` ou `~/.aws/credentials`), jamais dans le code. Le mode se choisit dans `08-conf.auto.tfvars` :

| | Learner Lab (AWS Academy) — réglage actuel | Compte AWS classique |
| --- | --- | --- |
| `learner_lab` | `true` | `false` |
| Régions | `us-east-1` → réplique `us-west-2` (seules régions ouvertes par le lab) | `eu-west-3` (Paris, énoncé) → réplique `eu-west-1` |
| Rôle des serveurs | `LabInstanceProfile` existant | Rôle dédié `AmazonSSMManagedInstanceCore` + profil créés par Terraform |
| Rôle de réplication | `LabRole` existant (accepte `s3.amazonaws.com`) | Rôle dédié au moindre privilège (bucket source et préfixe seulement) |
| Ressources créées | 26 | 31 |

Le Learner Lab interdit de créer des rôles IAM et refuse les régions européennes (vérifié le 20/12/2026). Le compte classique demande un utilisateur IAM administrateur (création de rôles, `iam:PassRole`) et une alerte de budget.


### Pourquoi les buckets passent par `awscc`

Le Learner Lab refuse `s3:GetBucketObjectLockConfiguration` (SCP de l'organisation). Le provider `aws` relit toujours ce réglage après avoir créé un `aws_s3_bucket` : l'`apply` échoue, quelle que soit la version (5.58, 5.100 et 6.0 testées). Le provider `awscc` (API Cloud Control) gère le même bucket sans cette lecture. Il n'a pas de `force_destroy` : chaque bucket porte un provisioner de destruction qui lance `scripts/vider-bucket.ps1` (AWS CLI requis) juste avant sa suppression, une fois l'ALB, la règle de réplication et la politique supprimés. Le script attend que les derniers logs différés soient arrivés. Si la suppression échoue quand même (`BucketNotEmpty`), relancer `terraform destroy` : le vidage est rejoué.

## Utilisation

```powershell
terraform init
terraform apply

# Répartition entre les serveurs A et B
$u = terraform output -raw alb_url
1..20 | % { (iwr $u -UseBasicParsing).Content }

# Trafic pour les logs, puis attendre ~5 min
1..200 | % { iwr $u -UseBasicParsing | Out-Null }
aws s3 ls "s3://$(terraform output -raw logs_bucket)/alb-logs/" --recursive

# Statut de réplication d'un vrai fichier .log.gz (pas ELBAccessLogTestFile)
aws s3api head-object --bucket <logs_bucket> --key <clé> --query ReplicationStatus          # COMPLETED
aws s3api head-object --bucket <replica_bucket> --key <clé> --query ReplicationStatus --region eu-west-1   # REPLICA

terraform destroy
terraform state list   # doit être vide
```

Délais à connaître : les logs de l'ALB arrivent par lots d'environ 5 minutes ; la réplication standard n'a pas de délai garanti, et AWS conseille d'attendre jusqu'à 15 minutes après l'activation du versioning avant les premières écritures.

## Origine du code

Le dépôt reprend l'historique du projet Terraform du groupe (`pizza-del-esgi`, dossiers `envs/`, `scripts/`, `.github/`). Le TP 5 est entièrement dans ce dossier `tp5-s3-cross-region/`, à partir du `squelette_infra_exemple` fourni avec le cours.

# State local pour ce TP (un seul opérateur, détruit après la démo).
# Pour un state partagé, décommenter et renseigner un bucket existant
# (versionné et chiffré), puis relancer `terraform init -migrate-state`.
#
# terraform {
#   backend "s3" {
#     region = "eu-west-1"
#     bucket = "<bucket-du-state>"
#     key    = "security/tp5-s3-cross-region/terraform.tfstate"
#   }
# }

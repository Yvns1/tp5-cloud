# Vide un bucket S3 versionné (toutes les versions et tous les marqueurs de
# suppression), juste avant sa suppression par terraform destroy.
# Appelé par le provisioner de destruction de s3-logs.tf et s3-replica.tf.
# Prérequis : AWS CLI v2 et identifiants du profil local.
# Code retour : 0 si le bucket est vide (ou absent), 1 sinon.
param(
    [Parameter(Mandatory)][string]$Bucket
)
[Console]::OutputEncoding = [Text.Encoding]::UTF8

# Région du bucket (None = us-east-1). L'appel passe par us-east-1, qui répond
# pour toutes les régions : pas besoin de région par défaut dans ~/.aws/config. Seul NoSuchBucket compte comme
# « absent » : une session expirée, un 403 ou une panne réseau font échouer
# le destroy, qui pourra être relancé.
$loc = aws s3api get-bucket-location --bucket $Bucket --region us-east-1 --output text 2>&1
if ($LASTEXITCODE -ne 0) {
    if ("$loc" -match '\(NoSuchBucket\)') {
        Write-Host "Bucket $Bucket absent : rien a vider."
        exit 0
    }
    Write-Host "get-bucket-location a echoue sur ${Bucket} : $loc"
    exit 1
}
$Region = "$loc".Trim()
if ($Region -eq '' -or $Region -eq 'None') { $Region = 'us-east-1' }

# Les access logs de l'ALB arrivent en différé (environ 5 min) : le bucket
# n'est déclaré vide qu'après 6 listes vides consécutives, à 60 s d'écart (5 min).
$videsDeSuite = 0
for ($tour = 1; $tour -le 300; $tour++) {
    # Une seule page : au plus 1000 entrées (Versions + DeleteMarkers cumulés),
    # soit la limite d'un appel delete-objects.
    $json = aws s3api list-object-versions --bucket $Bucket --region $Region --max-keys 1000 --no-paginate --output json
    if ($LASTEXITCODE -ne 0) { Write-Host "list-object-versions a echoue sur $Bucket"; exit 1 }

    $page = ($json | Out-String) | ConvertFrom-Json
    $objets = @()
    foreach ($v in @($page.Versions) + @($page.DeleteMarkers)) {
        if ($v) { $objets += @{ Key = $v.Key; VersionId = $v.VersionId } }
    }

    if ($objets.Count -eq 0) {
        $videsDeSuite++
        if ($videsDeSuite -ge 6) {
            Write-Host "Bucket $Bucket vide."
            exit 0
        }
        Write-Host "Bucket ${Bucket} : vide ($videsDeSuite/6), attente des logs differes..."
        Start-Sleep -Seconds 60
        continue
    }
    $videsDeSuite = 0

    $fichier = [IO.Path]::GetTempFileName()
    try {
        $corps = @{ Objects = $objets; Quiet = $true } | ConvertTo-Json -Depth 5 -Compress
        [IO.File]::WriteAllText($fichier, $corps)
        $sortie = aws s3api delete-objects --bucket $Bucket --region $Region --delete "file://$fichier" --output json
        if ($LASTEXITCODE -ne 0) { Write-Host "delete-objects a echoue sur $Bucket"; exit 1 }
        # DeleteObjects répond 200 même si des objets n'ont pas été supprimés :
        # les échecs sont listés dans Errors.
        if ($sortie) {
            $res = ($sortie | Out-String) | ConvertFrom-Json
            if ($res.Errors) {
                $res.Errors | ForEach-Object { Write-Host "Echec $($_.Key) : $($_.Code) $($_.Message)" }
                exit 1
            }
        }
    }
    finally {
        Remove-Item $fichier -ErrorAction SilentlyContinue
    }
    Write-Host "Bucket ${Bucket} : $($objets.Count) version(s) supprimee(s)."
}

Write-Host "Bucket $Bucket toujours non vide apres 300 passes."
exit 1

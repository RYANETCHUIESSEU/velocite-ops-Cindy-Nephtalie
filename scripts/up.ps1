<#
.SYNOPSIS
  Monte VéloCité de zéro sur le poste. Rejouable : un second passage ne
  change rien.

.DESCRIPTION
  Étapes : cluster kind, images, outils (Prometheus, Grafana, Argo),
  environnement, applications, bilan quotidien, tests de fumée.
  Avec -Controle : prouve que rien ne reste à appliquer.

.EXAMPLE
  $env:TF_VAR_phrase_etat = Read-Host "Phrase du state"
  .\scripts\up.ps1 -Env dev
#>
param(
    [ValidateSet("dev", "prod")][string]$Env = "dev",
    [switch]$Leger,
    [switch]$SansImages,
    [switch]$Controle
)
. "$PSScriptRoot/commun.ps1"

Test-Prerequis -Outils docker, kind, tofu, kubectl
Test-PhraseEtat
$ns = "velocite-$Env"
[string[]]$varsCluster = @()
if ($Leger) { $varsCluster = @("-var=nb_workers=0") }
[string[]]$varsOutils = @()
if ($Leger) { $varsOutils = @("-var=leger=true") }

Invoke-Etape "Cluster kind (infra/00-cluster)" {
    Invoke-Commande tofu "-chdir=$Racine/infra/00-cluster" init -input=false
    Invoke-Commande tofu "-chdir=$Racine/infra/00-cluster" apply -input=false -auto-approve @varsCluster
    Invoke-Commande kubectl config use-context kind-velocite
}

if (-not $SansImages) {
    Invoke-Etape "Images VéloCité, construites et chargées dans kind" {
        & "$PSScriptRoot/charger-images.ps1"
    }
}

Invoke-Etape "Outils du cluster (infra/10-outils)" {
    Invoke-Commande tofu "-chdir=$Racine/infra/10-outils" init -input=false
    Invoke-Commande tofu "-chdir=$Racine/infra/10-outils" apply -input=false -auto-approve @varsOutils
}

Invoke-Etape "Environnement $Env (infra/20-env)" {
    Invoke-Commande tofu "-chdir=$Racine/infra/20-env" init -input=false
    Invoke-Commande tofu "-chdir=$Racine/infra/20-env" workspace select -or-create $Env
    Invoke-Commande tofu "-chdir=$Racine/infra/20-env" apply -input=false -auto-approve "-var-file=$Racine/infra/20-env/envs/$Env.tfvars"
}

Invoke-Etape "Applications ($ns)" {
    Invoke-Commande kubectl apply -k "$Racine/deploy/overlays/$Env"
    foreach ($r in (kubectl -n $ns get deployment,statefulset -o name)) {
        Invoke-Commande kubectl -n $ns rollout status $r --timeout=300s
    }
    Invoke-Commande kubectl -n $ns wait --for=condition=complete job --all --timeout=300s
}

Invoke-Etape "Bilan quotidien (workflows/)" {
    Invoke-Commande kubectl -n $ns apply -f "$Racine/workflows/rbac.yaml"
    Invoke-Commande kubectl -n $ns apply -f "$Racine/workflows/bilan-quotidien.yaml"
    Invoke-Commande kubectl -n $ns apply -f "$Racine/workflows/cron-bilan.yaml"
}

Invoke-Etape "Tests de fumée" {
    & "$PSScriptRoot/smoke.ps1" -Env $Env -Strict
}

if ($Controle) {
    Invoke-Etape "Contrôle d'idempotence : plus rien à appliquer" {
        $couches = @(
            @{ Dir = "infra/00-cluster"; Args = $varsCluster },
            @{ Dir = "infra/10-outils";  Args = $varsOutils },
            @{ Dir = "infra/20-env";     Args = @("-var-file=$Racine/infra/20-env/envs/$Env.tfvars") }
        )
        foreach ($c in $couches) {
            & tofu "-chdir=$Racine/$($c.Dir)" plan -input=false -detailed-exitcode @($c.Args)
            if ($LASTEXITCODE -ne 0) { throw "$($c.Dir) : il reste des changements (code $LASTEXITCODE)" }
        }
        & kubectl diff -k "$Racine/deploy/overlays/$Env"
        if ($LASTEXITCODE -ne 0) { throw "deploy/overlays/$Env : écart entre le dépôt et le cluster" }
    }
}

Show-Releve

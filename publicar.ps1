# Envia o jogo e o backend ao GitHub e, se pedido, gera o build do iPhone e atualiza a VPS.
#
#   .\publicar.ps1                      envia os dois repositorios
#   .\publicar.ps1 -Build               + tag v* (build iOS e TestFlight)
#   .\publicar.ps1 -Deploy              + atualiza a VPS por SSH
#   .\publicar.ps1 -Build -Deploy       tudo
#   .\publicar.ps1 -Build -Simular      so mostra o que faria
#
# Envia apenas o que ja esta commitado no master.
param(
    [switch]$Build,
    [switch]$Deploy,
    [switch]$Simular,
    [string]$Servidor = "admin@api.rampwheel.online",
    [string]$PastaServidor = "/opt/app/rampage-backend"
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$Backend = "https://github.com/AlissonDuarte/rampage-backend.git"

function Invoke-Passo([string]$Programa, [string[]]$Argumentos) {
    Write-Host "> $Programa $($Argumentos -join ' ')"
    if ($Simular) { return }
    & $Programa @Argumentos
    if ($LASTEXITCODE -ne 0) { throw "falhou: $Programa $($Argumentos -join ' ')" }
}

if ((git branch --show-current) -ne "master") { throw "troque para o branch master" }
$pendentes = git status --porcelain --untracked-files=no
if ($pendentes) { throw "ha mudancas sem commit:`n$($pendentes -join "`n")" }

Invoke-Passo git @("push", "origin", "master:main")

Write-Host "> separando o backend"
$hash = git subtree split --prefix=backend
if ($LASTEXITCODE -ne 0 -or -not $hash) { throw "git subtree split falhou" }
Invoke-Passo git @("push", $Backend, "${hash}:refs/heads/main")

if ($Build) {
    Invoke-Passo git @("fetch", "--tags", "origin")
    $dia = Get-Date -Format "yyyy.MM.dd"
    $ultimo = git tag -l "v$dia-*" | ForEach-Object { [int]($_ -replace '^.*-', '') } | Sort-Object | Select-Object -Last 1
    $tag = "v$dia-$([int]$ultimo + 1)"
    Invoke-Passo git @("tag", "-a", $tag, "-m", "Build $tag")
    Invoke-Passo git @("push", "origin", $tag)
    Write-Host "Build: https://github.com/AlissonDuarte/rampage-wheels/actions"
}

if ($Deploy) {
    # entra como usuario comum e vira root la dentro (-t deixa o sudo pedir a senha)
    Invoke-Passo ssh @("-t", $Servidor, "sudo -H bash -c 'cd $PastaServidor && git pull --ff-only && bash scripts/deploy.sh'")
}

Write-Host "Pronto."

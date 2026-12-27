<#
  publicar.ps1  -  Publica o BaseTec OS inteiro com um comando.

  Uso (PowerShell, na pasta do projeto):
    .\publicar.ps1                       # web + APK + site de download
    .\publicar.ps1 -SoWeb                # só o sistema online
    .\publicar.ps1 -SoApk                # só o APK (e a página de download)
    .\publicar.ps1 -Notas "Corrigi o almoço"   # texto que aparece no aviso de atualização
    .\publicar.ps1 -Obrigatoria          # força a atualização do APK

  O que faz:
    1. Aumenta o número da versão (pubspec.yaml: 1.0.0+N -> 1.0.0+N+1)
    2. flutter build web  -> firebase deploy (sistema online, app.basetecos.com.br)
    3. flutter build apk (assinado com a sua chave, só arm64 = celulares atuais)
    4. Envia o APK para o Supabase Storage (bucket público 'downloads'), porque o
       plano gratuito do Firebase Hosting não aceita arquivos .apk
    5. Gera site\pub\download\version.json (versão, link, checksum, tamanho, notas)
    6. firebase deploy do site (basetecos.com.br/app)

  Os SQLs e as funções do Supabase continuam manuais (supabase functions deploy).
#>
param(
  [switch]$SoWeb,
  [switch]$SoApk,
  [switch]$Obrigatoria,
  [string]$Notas = ""
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Rodar([string]$descricao, [scriptblock]$comando) {
  Write-Host ""
  Write-Host ">> $descricao" -ForegroundColor Cyan
  & $comando
  if ($LASTEXITCODE -ne 0) { throw "Falhou: $descricao (código $LASTEXITCODE)" }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$fazWeb = -not $SoApk
$fazApk = -not $SoWeb

# ---- chave de assinatura: sem ela o APK não pode ser publicado -------------
if ($fazApk -and -not (Test-Path "android\key.properties")) {
  throw "Falta o arquivo android\key.properties (chave de assinatura). Crie a chave primeiro (veja as instruções) - um APK assinado com outra chave não atualiza por cima do instalado."
}

# ---- 1) número da versão -----------------------------------------------------
$pubPath = Join-Path $PSScriptRoot "pubspec.yaml"
$pub = [System.IO.File]::ReadAllText($pubPath)
$m = [regex]::Match($pub, '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)')
if (-not $m.Success) { throw "Não achei 'version: x.y.z+N' no pubspec.yaml" }

$nome = $m.Groups[1].Value
$build = [int]$m.Groups[2].Value + 1
$pub = [regex]::Replace($pub, '(?m)^version:\s*.*$', "version: $nome+$build")
[System.IO.File]::WriteAllText($pubPath, $pub, $utf8)
Write-Host "Versão: $nome+$build" -ForegroundColor Green

# ---- 2) sistema online ---------------------------------------------------------
if ($fazWeb) {
  Rodar "flutter build web" { flutter build web --release --dart-define=APP_BUILD=$build }

  # Põe o número da versão nos arquivos, para nenhum navegador ficar na antiga.
  $idxPath = Join-Path $PSScriptRoot "build\web\index.html"
  $idx = [System.IO.File]::ReadAllText($idxPath)
  if (-not $idx.Contains("__VERSAO_BUILD__")) { throw "Não achei __VERSAO_BUILD__ em build\web\index.html" }
  [System.IO.File]::WriteAllText($idxPath, $idx.Replace("__VERSAO_BUILD__", "$build"), $utf8)

  $bootPath = Join-Path $PSScriptRoot "build\web\flutter_bootstrap.js"
  $boot = [System.IO.File]::ReadAllText($bootPath)
  $alvo = '"mainJsPath":"main.dart.js"'
  if (-not $boot.Contains($alvo)) { throw "Não achei mainJsPath em build\web\flutter_bootstrap.js" }
  $novo = '"mainJsPath":"main.dart.js?v=' + $build + '"'
  [System.IO.File]::WriteAllText($bootPath, $boot.Replace($alvo, $novo), $utf8)

  Rodar "firebase deploy (sistema online)" { firebase deploy --only hosting }
}

# ---- 3) APK ------------------------------------------------------------------------
if ($fazApk) {
  Rodar "flutter build apk" { flutter build apk --release --target-platform android-arm64 --dart-define=APP_BUILD=$build }

  $apkOrigem = "build\app\outputs\flutter-apk\app-release.apk"
  if (-not (Test-Path $apkOrigem)) { throw "APK não encontrado em $apkOrigem" }

  # O APK NÃO vai para site\pub (o Firebase gratuito recusa .apk). Fica em build\publicar.
  $pastaApk = "build\publicar"
  New-Item -ItemType Directory -Force -Path $pastaApk | Out-Null
  $nomeApk = "basetec-os-$build.apk"
  Copy-Item $apkOrigem "$pastaApk\$nomeApk" -Force

  # garante que nenhum .apk antigo fique na pasta do site
  $pasta = "site\pub\download"
  New-Item -ItemType Directory -Force -Path $pasta | Out-Null
  Get-ChildItem $pasta -Filter *.apk -ErrorAction SilentlyContinue | Remove-Item -Force

  $sha = (Get-FileHash "$pastaApk\$nomeApk" -Algorithm SHA256).Hash.ToLower()
  $mb = [math]::Round((Get-Item "$pastaApk\$nomeApk").Length / 1MB, 1)

  # ---- envia o APK ao Supabase Storage -------------------------------------------
  $ref = "keskfeosicebeewcowwg"
  $apkUrl = "https://$ref.supabase.co/storage/v1/object/public/downloads/$nomeApk"
  Write-Host ""
  Write-Host ">> enviando $nomeApk ($mb MB) ao Supabase Storage" -ForegroundColor Cyan
  $enviou = $false
  try {
    & npx supabase@latest storage cp "$pastaApk\$nomeApk" "ss:///downloads/$nomeApk" --experimental --linked
    if ($LASTEXITCODE -eq 0) { $enviou = $true }
  } catch { $enviou = $false }

  if (-not $enviou) {
    Write-Host ""
    Write-Host "Não consegui enviar pelo terminal. Envie MANUALMENTE:" -ForegroundColor Yellow
    Write-Host "  1) Supabase > Storage > bucket 'downloads' > Upload file"
    Write-Host "  2) Escolha o arquivo: $((Resolve-Path "$pastaApk\$nomeApk").Path)"
    Write-Host "  3) Quando terminar o upload, volte aqui."
    Read-Host "Aperte Enter quando o upload estiver concluído"
  }

  $versao = [ordered]@{
    versionCode = $build
    versionName = "$nome+$build"
    apkUrl      = $apkUrl
    sha256      = $sha
    tamanhoMB   = $mb
    obrigatoria = [bool]$Obrigatoria
    notas       = $Notas
    data        = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  }
  [System.IO.File]::WriteAllText(
    (Join-Path $PSScriptRoot "$pasta\version.json"),
    ($versao | ConvertTo-Json), $utf8)

  Push-Location site
  try {
    Rodar "firebase deploy (site basetecos.com.br)" { firebase deploy --only hosting:site }
  } finally {
    Pop-Location
  }
}

Write-Host ""
Write-Host "Pronto! Versão $nome+$build publicada." -ForegroundColor Green
if ($fazWeb) { Write-Host "  Sistema:  https://app.basetecos.com.br" }
if ($fazApk) { Write-Host "  APK:      https://www.basetecos.com.br/app" }

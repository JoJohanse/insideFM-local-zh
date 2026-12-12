#Requires -Version 5.1
<#
  insideFM-local-zh -- one-shot installer for the VODKA subtitle-overlay mod.

  What it does (run once; run again only to change settings):
    1. Locates vodka-win64 (or takes -Vodka) and its mods folder.
    2. Downloads the upstream FishSub release (overlay app + embedded Python runtime)
       if the payload is missing, verifies its SHA-256, and unpacks it under
       mods\insideFM-local-zh\.
    3. Applies this project's memory-refactor patches to the overlay sources.
    4. Drops insidefm.asi + insidefm.ini into mods\, so VODKA starts the overlay with
       the game and kills it on exit.
    5. Optionally downloads the subtitle resource packs now (-DownloadResources).

  It never touches the game install. Re-running is safe: existing files are kept
  unless -Force is given.
#>
[CmdletBinding()]
param(
  [string]$Vodka,
  [switch]$DownloadResources,
  [switch]$Force,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Repo    = $PSScriptRoot
$Log     = Join-Path $Repo 'install.log'
$Asi     = Join-Path $Repo 'dist\insidefm.asi'
$Ini     = Join-Path $Repo 'dist\insidefm.ini'
$PatchDir= Join-Path $Repo 'src\patch'
$PayloadName = 'insideFM-local-zh'

# Upstream release we patch. Bump together with the patches if the layout changes.
$Upstream = @{
  Url    = 'https://github.com/yiiyaahaa/fishsub/releases/download/v1.7.9.5/FishSub-v1.7.9.5-win64.zip'
  Sha256 = '6563aeeaea7edd3725db3428c35ec42a27bde109a3eebc7994dfdf19f56964b2'
  Mirrors = @(
    'https://ghfast.top/https://github.com/yiiyaahaa/fishsub/releases/download/v1.7.9.5/FishSub-v1.7.9.5-win64.zip',
    'https://gh-proxy.com/https://github.com/yiiyaahaa/fishsub/releases/download/v1.7.9.5/FishSub-v1.7.9.5-win64.zip'
  )
}

function Write-Log([string]$m) {
  $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  Add-Content -LiteralPath $Log -Value $line -Encoding UTF8
  Write-Host $line
}

function Resolve-Vodka([string]$Start) {
  $cands = @()
  if ($Start) { $cands += $Start }
  $cands += @(
    'E:\GAME\GTA6\vodka-win64',
    'D:\Games\vodka-win64',
    'C:\Games\vodka-win64'
  )
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'vodka.exe'))) { return (Resolve-Path -LiteralPath $c).Path }
  }
  # Last resort: search common roots one level down.
  foreach ($root in @('E:\GAME\GTA6','D:\Games','C:\Games')) {
    if (-not (Test-Path -LiteralPath $root)) { continue }
    $hit = Get-ChildItem -LiteralPath $root -Filter 'vodka.exe' -File -Recurse -Depth 2 -ErrorAction SilentlyContinue |
           Select-Object -First 1
    if ($hit) { return $hit.DirectoryName }
  }
  return $null
}

function Get-FileSha256([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Invoke-Download([string]$Dest, [string[]]$Urls, [string]$ExpectSha) {
  foreach ($u in $Urls) {
    try {
      Write-Log "download $u"
      # curl.exe ships with Windows 10+ and resumes better than Invoke-WebRequest here.
      & curl.exe -L --fail --retry 3 --retry-all-errors -C - --connect-timeout 20 -o $Dest $u
      if ($LASTEXITCODE -ne 0) { throw "curl exit $LASTEXITCODE" }
      if ((Test-Path -LiteralPath $Dest) -and (Get-FileSha256 $Dest) -eq $ExpectSha) {
        Write-Log 'download verified'
        return $true
      }
      Write-Log 'checksum mismatch, trying next mirror'
    } catch {
      Write-Log ("download failed: {0}" -f $_.Exception.Message)
    }
  }
  return $false
}

# ---------------------------------------------------------------- resolve targets
if (-not $Vodka) { $Vodka = Resolve-Vodka '' }
if (-not $Vodka) { throw 'vodka-win64 not found. Pass -Vodka "path\to\vodka-win64".' }
$Mods = Join-Path $Vodka 'mods'
if (-not (Test-Path -LiteralPath $Mods)) { New-Item -ItemType Directory -Path $Mods | Out-Null }
$Payload = Join-Path $Mods $PayloadName
Write-Log "VODKA: $Vodka"
Write-Log "payload: $Payload"

if ($DryRun) {
  Write-Log 'DryRun: no files written.'
  return
}

# ---------------------------------------------------------------- 1. payload
$needPayload = $Force -or -not (Test-Path -LiteralPath (Join-Path $Payload 'FishSub.pyw'))
if ($needPayload) {
  $zip = Join-Path $env:TEMP 'insidefm-upstream.zip'
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
  $urls = @($Upstream.Url) + $Upstream.Mirrors
  if (-not (Invoke-Download $zip $urls $Upstream.Sha256)) {
    throw 'Could not download the upstream FishSub release (all mirrors failed).'
  }
  Write-Log 'extracting payload'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  if (Test-Path -LiteralPath $Payload) { Remove-Item -LiteralPath $Payload -Recurse -Force }
  [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $Payload, [System.Text.Encoding]::UTF8)
  Remove-Item -LiteralPath $zip -Force
  Write-Log 'payload extracted'
} else {
  Write-Log 'payload already present (use -Force to re-extract)'
}

# ---------------------------------------------------------------- 2. patches
if (Test-Path -LiteralPath $PatchDir) {
  $git = Get-Command git -ErrorAction SilentlyContinue
  foreach ($p in Get-ChildItem -LiteralPath $PatchDir -Filter '*.patch') {
    $target = $p.Name -replace '\.patch$', ''
    $tp = Join-Path $Payload $target
    if (-not (Test-Path -LiteralPath $tp)) { Write-Log "patch target missing: $target"; continue }
    if ($git) {
      & git -C $Payload apply --check $p.FullName 2>$null
      if ($LASTEXITCODE -eq 0) {
        & git -C $Payload apply $p.FullName
        Write-Log "patched $target"
      } else {
        Write-Log "patch $target already applied or not applicable; skipped"
      }
    } else {
      Write-Log 'git not found; cannot apply patches. Install Git, or use the pre-patched release.'
    }
  }
}

# ---------------------------------------------------------------- 3. ASI + ini
Copy-Item -LiteralPath $Asi -Destination (Join-Path $Mods 'insidefm.asi') -Force
Copy-Item -LiteralPath $Ini -Destination (Join-Path $Mods 'insidefm.ini') -Force
Write-Log 'installed insidefm.asi + insidefm.ini'

# First-run config.json from the patched defaults.
$cfg = Join-Path $Payload 'config.json'
if ($Force -or -not (Test-Path -LiteralPath $cfg)) {
  Copy-Item -LiteralPath (Join-Path $Payload 'config.default.json') -Destination $cfg -Force
  Write-Log 'wrote config.json'
}

# ---------------------------------------------------------------- 4. resources (optional)
if ($DownloadResources) {
  $launcher = Join-Path $Payload 'FishSub启动器.exe'
  if (Test-Path -LiteralPath $launcher) {
    Write-Log 'launching the resource downloader (first run)'
    Start-Process -FilePath $launcher -WorkingDirectory $Payload
    Write-Log 'click 下载 in the launcher to fetch the four resource packs, then close it'
  } else {
    Write-Log 'launcher exe missing; open the overlay once to fetch resources'
  }
}

Write-Log 'done. Start the game through VODKA; the overlay follows it automatically.'
Write-Log ("To change settings later, re-run this installer or edit {0}\insidefm.ini / config.json" -f $Mods)

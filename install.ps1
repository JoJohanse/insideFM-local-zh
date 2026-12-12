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

# ---------------------------------------------------------------- 4. resources
$Packs = @(
  @{ Id='music'; Name='LocalizationPlus-Database-Music-2026.12.7.zip';  Size=50673095;  Optional=$false },
  @{ Id='radio'; Name='LocalizationPlus-Database-Radio-2026.12.7.zip';  Size=36241317;  Optional=$false },
  @{ Id='npc';   Name='LocalizationPlus-Database-NPC-2026.12.7.zip';    Size=83148109;  Optional=$false },
  @{ Id='police';Name='LocalizationPlus-Database-Police-2026.12.7.zip'; Size=2070438918; Optional=$true }
)
$RelBase = 'https://github.com/liusihang/Veyra-LocalizationPlus/releases/download/localizationplus-db-2026.12.7/'
$MirrorBase = 'https://ghfast.top/'

function Get-PackStatus {
  $missing = @()
  foreach ($p in $Packs) {
    $sub = if ($p.Id -eq 'police') { 'police' } else { $p.Id }
    $dir = Join-Path (Join-Path $Payload 'GameSub') $sub
    if (-not (Test-Path -LiteralPath $dir)) { $missing += $p.Id; continue }
    if (-not (Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) { $missing += $p.Id }
  }
  return $missing
}

$missingPacks = Get-PackStatus
if ($missingPacks.Count -gt 0) {
  Write-Log ("missing resource packs: {0}" -f ($missingPacks -join ', '))
  Write-Log 'the overlay cannot recognise anything without them (no lyrics, no captions)'
}
if ($DownloadResources -and $missingPacks.Count -gt 0) {
  $tmp = Join-Path $env:TEMP 'insidefm-packs'
  if (-not (Test-Path -LiteralPath $tmp)) { New-Item -ItemType Directory -Path $tmp | Out-Null }
  foreach ($p in $Packs) {
    if ($missingPacks -notcontains $p.Id) { continue }
    $zip = Join-Path $tmp $p.Name
    if ((Test-Path -LiteralPath $zip) -and ((Get-Item $zip).Length -lt $p.Size)) {
      Remove-Item -LiteralPath $zip -Force
    }
    if (-not (Test-Path -LiteralPath $zip)) {
      Write-Log ("downloading {0} ({1:N0} MB)" -f $p.Id, ($p.Size/1MB))
      $urls = @(($MirrorBase + $RelBase + $p.Name), ($RelBase + $p.Name))
      $ok = $false
      foreach ($u in $urls) {
        for ($try = 1; $try -le 3; $try++) {
          & curl.exe -L --fail -C - --connect-timeout 25 --max-time 3600 -o $zip $u
          if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $zip) -and ((Get-Item $zip).Length -ge $p.Size)) { $ok = $true; break }
          Start-Sleep -Seconds 3
        }
        if ($ok) { break }
      }
      if (-not $ok) {
        if ($p.Optional) { Write-Log ("{0} download failed; skipping (police HUD will be off)" -f $p.Id); continue }
        throw ("Failed to download the required {0} resource pack." -f $p.Id)
      }
    }
    Write-Log ("extracting {0}" -f $p.Id)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    try {
      [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $Payload, [System.Text.Encoding]::UTF8)
    } catch {
      Write-Log ("{0}: extract error ({1}); trying entry-by-entry" -f $p.Id, $_.Exception.Message)
      $za = [System.IO.Compression.ZipFile]::OpenRead($zip)
      foreach ($e in $za.Entries) {
        try {
          $dest = Join-Path $Payload $e.FullName
          $dir = Split-Path -Parent $dest
          if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
          [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
        } catch { Write-Log ("  skipped {0}" -f $e.FullName) }
      }
      $za.Dispose()
    }
    Remove-Item -LiteralPath $zip -Force
  }
}
# Police ships as a compact .distribution tree; let the upstream preparer expand it.
$prep = Join-Path $Payload '_prepare.py'
if ((Test-Path -LiteralPath (Join-Path $Payload 'GameSub\prepare-needed.txt')) -and (Test-Path -LiteralPath $prep)) {
  Write-Log 'preparing police resources (one-time, large)'
  & (Join-Path $Payload 'runtime\python.exe') $prep (Join-Path $Payload 'GameSub') | Out-Host
}
$after = Get-PackStatus
if ($after.Count -gt 0) {
  Write-Log ("still missing: {0} -- open FishSub启动器.exe and click 下载 to fetch them" -f ($after -join ', '))
} else {
  Write-Log 'all resource packs present'
}

Write-Log 'done. Start the game through VODKA; the overlay follows it automatically.'
Write-Log ("To change settings later, re-run this installer or edit {0}\insidefm.ini / config.json" -f $Mods)

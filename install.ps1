#Requires -Version 5.1
<#
  insideFM-local-zh -- one-shot installer for the VODKA subtitle-overlay mod.

  What it does (run once; run again only to change settings):
    1. Locates vodka-win64 (or takes -Vodka) and its mods folder.
    2. Downloads the upstream overlay release (overlay app + embedded Python runtime)
       if the payload is missing, verifies its SHA-256, and unpacks it under
       mods\insideFM-local-zh\.
    3. Applies this project's memory-refactor patches to the overlay sources.
    4. Drops insidefm.asi + insidefm.ini into mods\, so VODKA starts the overlay with
       the game and kills it on exit.
    5. Unpacks the subtitle resource packs from packs\ (shipped with the repo,
       verified by SHA-256; no upstream download needed).

  It never touches the game install. Re-running is safe: existing files are kept
  unless -Force is given.
#>
[CmdletBinding()]
param(
  [string]$Vodka,
  [string]$PacksDir,
  [switch]$SkipPackHash,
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
# this fork renames the upstream entry script; accept either name when probing
$needPayload = $Force -or -not ((Test-Path -LiteralPath (Join-Path $Payload 'insideFM.py')) -or (Test-Path -LiteralPath (Join-Path $Payload 'FishSub.pyw')))
if ($needPayload) {
  $zip = Join-Path $env:TEMP 'insidefm-upstream.zip'
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
  $urls = @($Upstream.Url) + $Upstream.Mirrors
  if (-not (Invoke-Download $zip $urls $Upstream.Sha256)) {
    throw 'Could not download the upstream overlay release (all mirrors failed).'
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

# The upstream payload ships its files as FishSub.pyw / FishSub启动器.exe / fishsub.ico;
# this fork renames them to insideFM.* so nothing user-visible carries the old name.
foreach ($pair in @(@('FishSub.pyw', 'insideFM.py'), @('fishsub.ico', 'insideFM.ico'))) {
  $src = Join-Path $Payload $pair[0]
  $dst = Join-Path $Payload $pair[1]
  if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) {
    Move-Item -LiteralPath $src -Destination $dst -Force
    Write-Log ("renamed {0} -> {1}" -f $pair[0], $pair[1])
  }
}
# ship our rebuilt launcher (compiled from the patched _launcher.cs) and drop the old exe
$launcher = Join-Path $Payload 'insideFM启动器.exe'
if (Test-Path -LiteralPath (Join-Path $Repo 'dist\insideFM启动器.exe')) {
  Copy-Item -LiteralPath (Join-Path $Repo 'dist\insideFM启动器.exe') -Destination $launcher -Force
  $oldExe = Join-Path $Payload 'FishSub启动器.exe'
  if (Test-Path -LiteralPath $oldExe) { Remove-Item -LiteralPath $oldExe -Force }
  Write-Log 'installed insideFM启动器.exe'
}

# ---------------------------------------------------------------- 2. patches
if (Test-Path -LiteralPath $PatchDir) {
  $git = Get-Command git -ErrorAction SilentlyContinue
  foreach ($p in Get-ChildItem -LiteralPath $PatchDir -Filter '*.patch' | Sort-Object Name) {
    # Patch name -> target file: exact stem, or a stem that carries a label
    # (insideFM.py.radio-panel.patch -> insideFM.py) so one file can take
    # several patches in alphabetical order.
    $stem = $p.Name -replace '\.patch$', ''
    $target = $null
    # Root files first (that is where the overlay's own sources live), then a
    # recursive sweep so nested upstream files can be patched too
    # (veyra_worker.py -> app/gamesub/veyra_worker.py).
    $candidates = @(Get-ChildItem -LiteralPath $Payload -File)
    foreach ($f in $candidates) {
      if ($stem -eq $f.Name -or $stem.StartsWith($f.Name + '.')) {
        if (-not $target -or $f.Name.Length -gt $target.Length) { $target = $f.Name }
      }
    }
    if (-not $target) {
      foreach ($f in Get-ChildItem -LiteralPath $Payload -File -Recurse -ErrorAction SilentlyContinue) {
        if ($stem -eq $f.Name -or $stem.StartsWith($f.Name + '.')) {
          if (-not $target -or $f.Name.Length -gt $target.Length) { $target = $f.Name }
        }
      }
    }
    if (-not $target) { Write-Log "patch target missing: $stem"; continue }
    if ($git) {
      # git writes patch diagnostics to stderr; under Stop that would kill the
      # whole install, so relax the preference just around these calls.
      $prevEap = $ErrorActionPreference
      $ErrorActionPreference = 'Continue'
      try {
        $out = & git -C $Payload apply --check $p.FullName 2>&1
        if ($LASTEXITCODE -eq 0) {
          $out = & git -C $Payload apply $p.FullName 2>&1
          if ($LASTEXITCODE -eq 0) {
            Write-Log "patched $target"
          } else {
            Write-Log ("patch {0} failed: {1}" -f $target, (($out | Out-String).Trim()))
          }
        } else {
          Write-Log "patch $target already applied or not applicable; skipped"
        }
      } finally {
        $ErrorActionPreference = $prevEap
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
# Resource packs: the three small zips ship with the repo in <repo>\packs\. Police
# (3.4 GB) is NOT redistributed -- users download it from the upstream project
# (Veyra-LocalizationPlus releases) and drop it in packs\. Names, sizes and
# SHA-256: packs\README.md. Data: GPL-3.0 (see THIRD-PARTY.md).
$Packs = @(
  @{ Id='music';  Name='LocalizationPlus-Database-Music-2026.12.8.zip';  Bytes=50949074;   Sha256='383f99b24c1be4315c1b39a69e5cd73c2afee4be04132114bca7837d610b2732'; Optional=$false },
  @{ Id='radio';  Name='LocalizationPlus-Database-Radio-2026.12.8.zip';  Bytes=36441395;   Sha256='0b1bb778d84c2927bf6808e51ea54fc7be068c56bfdd8bc89a16c8ec980cfece'; Optional=$false },
  @{ Id='npc';    Name='LocalizationPlus-Database-NPC-2026.12.8.zip';    Bytes=84064908;   Sha256='014c461b040190d6259bc4d580749918b1f3439824ed3425978504afe9326f7b'; Optional=$false },
  @{ Id='police'; Name='LocalizationPlus-Database-Police-2026.12.8.zip'; Bytes=3427014344; Sha256='7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af'; Optional=$true }
)

function Get-PackDirs {
  $dirs = @()
  if ($PacksDir) { $dirs += $PacksDir }
  $dirs += @((Join-Path $Repo 'packs'), (Join-Path $Repo 'dist\packs'))
  return $dirs
}

function Join-PackParts([string[]]$Parts, [string]$Out) {
  # Concatenate release volumes (< 2 GiB each) back into one zip.
  $dst = [System.IO.File]::Create($Out)
  try {
    foreach ($p in $Parts) {
      $src = [System.IO.File]::OpenRead($p)
      try { $src.CopyTo($dst, 1048576) } finally { $src.Dispose() }
    }
  } finally {
    $dst.Dispose()
  }
}

function Find-PackSource([hashtable]$Pack) {
  # Returns @{ Path = <zip to read>; Temp = <delete afterwards?> } or $null.
  # Accepts either the whole zip or GitHub-release style volumes <Name>.part1..partN
  foreach ($d in Get-PackDirs) {
    if (-not (Test-Path -LiteralPath $d)) { continue }
    $zip = Join-Path $d $Pack.Name
    if (Test-Path -LiteralPath $zip) { return @{ Path = (Resolve-Path -LiteralPath $zip).Path; Temp = $false } }
    $parts = @()
    for ($i = 1; ; $i++) {
      $pp = Join-Path $d ("{0}.part{1}" -f $Pack.Name, $i)
      if (-not (Test-Path -LiteralPath $pp)) { break }
      $parts += (Resolve-Path -LiteralPath $pp).Path
    }
    if ($parts.Count -ge 2) {
      $sum = ($parts | ForEach-Object { (Get-Item -LiteralPath $_).Length } | Measure-Object -Sum).Sum
      if ($sum -ne $Pack.Bytes) {
        throw ("{0}: volumes add up to {1} bytes, expected {2} -- a volume is missing?" -f $Pack.Name, $sum, $Pack.Bytes)
      }
      $tmp = Join-Path $env:TEMP ("insidefm-pack-" + $Pack.Name)
      if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
      Write-Log ("{0}: joining {1} parts" -f $Pack.Id, $parts.Count)
      Join-PackParts $parts $tmp
      return @{ Path = $tmp; Temp = $true }
    }
  }
  return $null
}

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

function Expand-PackZip([string]$Zip, [string]$Id) {
  # Entry-by-entry with overwrite: every pack carries its own GameSub\resources.json,
  # so ExtractToDirectory() would abort on the second pack.
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $za = [System.IO.Compression.ZipFile]::OpenRead($Zip)
  try {
    foreach ($e in $za.Entries) {
      if ([string]::IsNullOrEmpty($e.Name)) { continue }
      try {
        $dest = Join-Path $Payload $e.FullName
        $dir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
      } catch { Write-Log ("  skipped {0}: {1}" -f $e.FullName, $_.Exception.Message) }
    }
  } finally {
    $za.Dispose()
  }
}

$missingPacks = @(Get-PackStatus)
if ($missingPacks.Count -gt 0) {
  Write-Log ("missing resource packs: {0}" -f ($missingPacks -join ', '))
  Write-Log 'the overlay cannot recognise anything without them (no lyrics, no captions)'
}
foreach ($p in $Packs) {
  if ($missingPacks -notcontains $p.Id) { Write-Log ("{0}: already installed" -f $p.Id); continue }
  $src = Find-PackSource $p
  if (-not $src) {
    $msg = "pack {0} is missing -- download {1} from the Veyra-LocalizationPlus releases and put it in packs\ (see packs\README.md)" -f $p.Id, $p.Name
    if ($p.Optional) { Write-Log ($msg + ' -- skipping, police channel unavailable'); continue }
    throw $msg
  }
  try {
    if (-not $SkipPackHash) {
      $len = (Get-Item -LiteralPath $src.Path).Length
      if ($len -ne $p.Bytes) { throw ("{0}: size mismatch ({1} != {2}) -- incomplete pack, or a Git LFS pointer" -f $p.Name, $len, $p.Bytes) }
      Write-Log ("{0}: verifying sha256" -f $p.Id)
      if ((Get-FileSha256 $src.Path) -ne $p.Sha256) { throw ("{0}: SHA-256 mismatch" -f $p.Name) }
    }
    Write-Log ("extracting {0}" -f $p.Id)
    Expand-PackZip $src.Path $p.Id
  } finally {
    if ($src.Temp -and (Test-Path -LiteralPath $src.Path)) { Remove-Item -LiteralPath $src.Path -Force -ErrorAction SilentlyContinue }
  }
}
# Police ships as a compact .distribution tree; let the upstream preparer expand it.
$prep = Join-Path $Payload '_prepare.py'
if ((Test-Path -LiteralPath (Join-Path $Payload 'GameSub\prepare-needed.txt')) -and (Test-Path -LiteralPath $prep)) {
  Write-Log 'preparing police resources (one-time, large)'
  & (Join-Path $Payload 'runtime\python.exe') $prep (Join-Path $Payload 'GameSub') | Out-Host
}
# Regenerate GameSub\resources.available.json so the engine only opens libs that exist.
$packsPy = Join-Path $Payload '_packs.py'
$py = Join-Path $Payload 'runtime\python.exe'
if ((Test-Path -LiteralPath $packsPy) -and (Test-Path -LiteralPath $py)) {
  & $py $packsPy (Join-Path $Payload 'GameSub') | ForEach-Object { Write-Log ("packs: {0}" -f $_) }
}
$after = @(Get-PackStatus)
if ($after.Count -gt 0) {
  Write-Log ("still missing: {0} -- get the missing pack(s) from Veyra-LocalizationPlus and re-run" -f ($after -join ', '))
} else {
  Write-Log 'all resource packs present'
}

Write-Log 'done. Start the game through VODKA; the overlay follows it automatically.'
Write-Log ("To change settings later, re-run this installer or edit {0}\insidefm.ini / config.json" -f $Mods)

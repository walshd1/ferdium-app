<#
.SYNOPSIS
  Builds and deploys the portable Ferdium app without the zip
  compress/extract round-trip, copying only changed files - or builds the
  distributable zip with -Zip.

.DESCRIPTION
  Deploy mode mirrors the electron-builder 'dir' target output
  (out\win-unpacked) onto the drive with robocopy. The FerdiumAppData folder
  and any Syncthing files on the drive are never touched, and the portable
  marker folder is created if missing.

  Zip mode (-Zip) builds out\Ferdium-win-Portable-<version>-x64.zip instead,
  with the portable marker folder embedded - for seeding a new drive or
  sharing the build.

  Before building, the script verifies node_modules uses pnpm's hoisted
  layout: electron-builder's module collector crashes the process silently
  on the default symlinked layout (see docs/PORTABLE-BUILD.md).

.EXAMPLE
  .\scripts\deploy-to-stick.ps1 -Destination E:\Ferdium -Build

.EXAMPLE
  .\scripts\deploy-to-stick.ps1 -Zip
#>
param(
  # Target folder on the portable drive (required unless -Zip).
  [string]$Destination,

  # Run the 'dir' target build before deploying.
  [switch]$Build,

  # Build the distributable portable zip instead of deploying.
  [switch]$Zip
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $Zip -and -not $Destination) {
  throw 'Pass -Destination <drive folder> to deploy, or -Zip to build the distributable zip.'
}

function Assert-BuildableLayout {
  # electron-builder 26's dependency collector dies silently (native stack
  # overflow) on pnpm's default symlinked node_modules. The hoisted layout
  # avoids it; refuse to start a build that is known to crash.
  if (Test-Path (Join-Path $root 'node_modules\.pnpm')) {
    throw @'
node_modules uses pnpm's symlinked layout, which crashes electron-builder.
Reinstall with the hoisted layout first:

  Remove-Item -Recurse -Force node_modules
  pnpm install --config.node-linker=hoisted --config.shamefully-hoist=true

(see docs/PORTABLE-BUILD.md)
'@
  }
}

if (Get-Process Ferdium -ErrorAction SilentlyContinue) {
  throw 'Ferdium is running - close it before building or deploying.'
}

if ($Zip) {
  Assert-BuildableLayout
  Push-Location $root
  try {
    # --publish never: electron-builder otherwise decides to publish
    # artifacts itself when it believes it is running in CI.
    pnpm build --win zip --x64 --publish never
    if ($LASTEXITCODE -ne 0) { throw "Build failed with exit code $LASTEXITCODE" }
  }
  finally { Pop-Location }

  $zipFile = Get-ChildItem (Join-Path $root 'out\Ferdium-win-Portable-*.zip') |
    Sort-Object LastWriteTime | Select-Object -Last 1
  Write-Host "Built $($zipFile.FullName) (portable marker embedded)."
  exit 0
}

if ($Build) {
  Assert-BuildableLayout
  Push-Location $root
  try {
    pnpm build --win dir --x64 --publish never
    if ($LASTEXITCODE -ne 0) { throw "Build failed with exit code $LASTEXITCODE" }
  }
  finally { Pop-Location }
}

$source = Join-Path $root 'out\win-unpacked'
if (-not (Test-Path (Join-Path $source 'Ferdium.exe'))) {
  throw "No build found at $source - run with -Build, or: pnpm build --win dir --x64 --publish never"
}

# Ensure the portable marker/data folder exists so the deployed app runs in
# portable mode from the first launch.
New-Item -ItemType Directory -Force -Path (Join-Path $Destination 'FerdiumAppData') | Out-Null

robocopy $source $Destination /MIR `
  /XD FerdiumAppData SyncthingConfig-win SyncthingConfig-mac SyncthingConfig-linux syncthing `
  /XF *.ps1 *.sh `
  /NJH /NDL
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }

Write-Host "Deployed to $Destination (data folder untouched)."
exit 0

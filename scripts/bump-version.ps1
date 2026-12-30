<#
.SYNOPSIS
    Bump Chamfer's SemVer version across VERSION, package manifests and lockfiles, Dockerfile, README, and CHANGELOG.md.

.EXAMPLE
    .\scripts\bump-version.ps1 patch           # 0.7.0 -> 0.7.1
    .\scripts\bump-version.ps1 minor           # 0.7.0 -> 0.8.0
    .\scripts\bump-version.ps1 0.8.0 -Commit   # set explicit version, commit, and tag v0.8.0
#>
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Target,
    [switch]$Commit
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
function Write-Utf8NoBom([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
}
$VersionFile = Join-Path $Root "VERSION"
$Current = (Get-Content -Raw -Encoding UTF8 $VersionFile).Trim()

if ($Current -notmatch '^(\d+)\.(\d+)\.(\d+)$') {
    throw "Invalid current VERSION: '$Current'"
}
$maj = [int]$Matches[1]; $min = [int]$Matches[2]; $pat = [int]$Matches[3]

switch ($Target.ToLowerInvariant()) {
    "major" { $Next = "$($maj + 1).0.0" }
    "minor" { $Next = "$maj.$($min + 1).0" }
    "patch" { $Next = "$maj.$min.$($pat + 1)" }
    default {
        if ($Target -notmatch '^\d+\.\d+\.\d+$') {
            throw "Target must be 'major', 'minor', 'patch', or X.Y.Z (got '$Target')"
        }
        $Next = $Target
    }
}

Get-Command -Name uv, npm -ErrorAction Stop | Out-Null
$Backend = Join-Path $Root "backend"
uv lock --check --project $Backend
if ($LASTEXITCODE -ne 0) { throw "The backend lockfile must be current before bumping the version." }

Write-Host "Bumping Chamfer: $Current -> $Next" -ForegroundColor Cyan

# Update the Python manifest and its lockfile together.
$Pyproject = Join-Path $Backend "pyproject.toml"
$UvLock = Join-Path $Backend "uv.lock"
$OriginalPyproject = [System.IO.File]::ReadAllBytes($Pyproject)
$OriginalUvLock = [System.IO.File]::ReadAllBytes($UvLock)
try {
    Write-Utf8NoBom $Pyproject ((Get-Content -Raw -Encoding UTF8 $Pyproject) -replace '(?m)^version = "[^"]+"', "version = `"$Next`"")
    uv lock --project $Backend
    if ($LASTEXITCODE -ne 0) { throw "Could not update backend/uv.lock." }
} catch {
    [System.IO.File]::WriteAllBytes($Pyproject, $OriginalPyproject)
    [System.IO.File]::WriteAllBytes($UvLock, $OriginalUvLock)
    throw
}

# npm updates the version in the manifest and both root fields in the lockfile.
foreach ($Package in @("frontend", "website", "cloudflare-gateway")) {
    npm --prefix (Join-Path $Root $Package) version $Next --no-git-tag-version --ignore-scripts --allow-same-version
    if ($LASTEXITCODE -ne 0) { throw "Could not update $Package version files." }
}

$FusionManifest = Join-Path $Root "fusion_addin/ChamferCamBridge/ChamferCamBridge.manifest"
Write-Utf8NoBom $FusionManifest ((Get-Content -Raw -Encoding UTF8 $FusionManifest) -replace '(?m)^(\s*"version"\s*:\s*)"[^"]+"', "`$1`"$Next`"")
Write-Utf8NoBom $VersionFile "$Next`n"

# 4. Dockerfile default build-arg
$df = Join-Path $Root "Dockerfile"
Write-Utf8NoBom $df ((Get-Content -Raw -Encoding UTF8 $df) -replace '(?m)^ARG CHAMFER_VERSION=.*$', "ARG CHAMFER_VERSION=$Next")

# 5. README release badge
$readme = Join-Path $Root "README.md"
$readmeText = (Get-Content -Raw -Encoding UTF8 $readme) -replace 'release-v\d+\.\d+\.\d+-1d2024', "release-v$Next-1d2024" `
    -replace 'alt="Release v\d+\.\d+\.\d+"', "alt=`"Release v$Next`""
Write-Utf8NoBom $readme $readmeText

# 6. Stamp CHANGELOG.md [Unreleased] -> [Next] - YYYY-MM-DD (if not already present)
$cl = Join-Path $Root "CHANGELOG.md"
$clText = Get-Content -Raw -Encoding UTF8 $cl
$today = Get-Date -Format "yyyy-MM-dd"
if ($clText -notmatch [regex]::Escape("## [$Next]")) {
    $clText = $clText -replace "## \[Unreleased\]\r?\n", "## [Unreleased]`n`n---`n`n## [$Next] - $today`n"
    Write-Utf8NoBom $cl $clText
}

Write-Host "Updated all manifests to v$Next." -ForegroundColor Green

if ($Commit) {
    Push-Location $Root
    try {
        git add -- VERSION CHANGELOG.md README.md Dockerfile backend/pyproject.toml backend/uv.lock frontend/package.json frontend/package-lock.json website/package.json website/package-lock.json cloudflare-gateway/package.json cloudflare-gateway/package-lock.json fusion_addin/ChamferCamBridge/ChamferCamBridge.manifest
        if ($LASTEXITCODE -ne 0) { throw "Could not stage release files." }
        git commit -m "chore(release): v$Next"
        if ($LASTEXITCODE -ne 0) { throw "Could not create the release commit." }
        git tag -a "v$Next" -m "Chamfer v$Next"
        if ($LASTEXITCODE -ne 0) { throw "Could not create the release tag." }
        Write-Host "Created local commit and annotated tag v$Next." -ForegroundColor Green
    } finally {
        Pop-Location
    }
} else {
    Write-Host "Review the version changes and CHANGELOG.md before committing." -ForegroundColor Gray
}

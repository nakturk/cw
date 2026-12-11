<#
.SYNOPSIS
    Builds the Windows 11 x64 Inno Setup installer for ChromaWall.
.DESCRIPTION
    Compiles the release binary (unless -SkipBuild is passed), extracts the
    crate version from Cargo.toml, and runs Inno Setup (ISCC.exe) to produce
    target\windows-installer\ChromaWall-<version>-x64-Setup.exe.
.EXAMPLE
    .\packaging\windows\build-installer.ps1
    .\packaging\windows\build-installer.ps1 -SkipBuild
    .\packaging\windows\build-installer.ps1 -Offline
#>

[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [switch]$Offline
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Resolve-Path (Join-Path $ScriptDir "..\..")

# Extract version from Cargo.toml
$CargoToml = Get-Content (Join-Path $RepoRoot "Cargo.toml") -Raw
if ($CargoToml -match '(?m)^version\s*=\s*"([^"]+)"') {
    $Version = $Matches[1]
} else {
    throw "Could not extract version from Cargo.toml"
}

# Build release executable unless skipped
if (-not $SkipBuild) {
    Push-Location $RepoRoot
    try {
        $CargoArgs = @("build", "--release")
        if ($Offline) { $CargoArgs += "--offline" }
        Write-Host "Building ChromaWall v$Version (release)..." -ForegroundColor Cyan
        & cargo @CargoArgs
        if ($LASTEXITCODE -ne 0) {
            throw "cargo build --release failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }
}

$BinaryPath = Join-Path $RepoRoot "target\release\chromawall.exe"
if (-not (Test-Path $BinaryPath)) {
    throw "Release binary not found at $BinaryPath"
}

# Locate Inno Setup Compiler (ISCC.exe)
$IsccCandidates = @(
    (Get-Command iscc.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path $_) }

$IsccPath = $IsccCandidates | Select-Object -First 1
if (-not $IsccPath) {
    throw "Inno Setup 6 (ISCC.exe) was not found. Install it with: winget install JRSoftware.InnoSetup"
}

$IssPath = Join-Path $ScriptDir "chromawall.iss"
Write-Host "Compiling Windows installer with Inno Setup..." -ForegroundColor Cyan
& $IsccPath "/DMyAppVersion=$Version" $IssPath
if ($LASTEXITCODE -ne 0) {
    throw "ISCC.exe failed with exit code $LASTEXITCODE"
}

$OutInstaller = Join-Path $RepoRoot "target\windows-installer\ChromaWall-$Version-x64-Setup.exe"
if (Test-Path $OutInstaller) {
    $SizeMB = [math]::Round((Get-Item $OutInstaller).Length / 1MB, 2)
    Write-Host ""
    Write-Host "Built Windows installer: $OutInstaller ($SizeMB MB)" -ForegroundColor Green
}

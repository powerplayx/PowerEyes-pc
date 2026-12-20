#requires -Version 5.0
<#
    Builds dist\PowerEyes.exe with Lazarus / Free Pascal.

    Requirements
      - Lazarus 4.8 with FPC 3.2.2 (64-bit Windows target) is tested. Newer
        Lazarus/FPC releases should also work.
      - windres.exe from the FPC bin folder is used to regenerate the Windows
        resources (icon, manifest, version information and vendor table).

    Usage
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 -LazarusDir C:\Lazarus
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 -SkipResources -NoZip

    If lazbuild.exe is not on PATH, set the LAZARUS_DIR environment variable to
    the folder containing lazbuild.exe, or pass -LazarusDir explicitly.
#>
[CmdletBinding()]
param(
    [string]$LazarusDir = $env:LAZARUS_DIR,
    [switch]$SkipResources,
    [switch]$NoZip
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

function Find-LazarusDirectory {
    param([string]$Hint)
    $candidates = @()
    if ($Hint) { $candidates += $Hint }
    if ($env:LAZARUS_DIR) { $candidates += $env:LAZARUS_DIR }
    $command = Get-Command lazbuild.exe -ErrorAction SilentlyContinue
    if ($command) { $candidates += (Split-Path -Parent $command.Source) }
    $candidates += @('C:\Lazarus', 'C:\lazarus', 'C:\Works\tools\Lazarus\app')
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath (Join-Path $candidate 'lazbuild.exe'))) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }
    return $null
}

function Find-FpcBinDirectory {
    param([string]$LazarusRoot)
    $fpcRoot = Join-Path $LazarusRoot 'fpc'
    if (Test-Path -LiteralPath $fpcRoot) {
        $dirs = Get-ChildItem -LiteralPath $fpcRoot -Directory -ErrorAction SilentlyContinue |
            ForEach-Object { Join-Path $_.FullName 'bin\x86_64-win64' }
        foreach ($dir in $dirs) {
            if (Test-Path -LiteralPath (Join-Path $dir 'fpc.exe')) { return $dir }
        }
    }
    $command = Get-Command fpc.exe -ErrorAction SilentlyContinue
    if ($command) { return (Split-Path -Parent $command.Source) }
    return $null
}

$resolvedLazarus = Find-LazarusDirectory -Hint $LazarusDir
if (-not $resolvedLazarus) {
    throw 'lazbuild.exe was not found. Install Lazarus, put lazbuild.exe on PATH, or set LAZARUS_DIR to the Lazarus folder.'
}
$lazbuild = Join-Path $resolvedLazarus 'lazbuild.exe'
$fpcBin = Find-FpcBinDirectory -LazarusRoot $resolvedLazarus
if ($fpcBin) {
    # windres invokes cpp.exe from the same folder, so make the whole folder visible.
    $env:PATH = "$fpcBin;$env:PATH"
}

if (-not $SkipResources) {
    $windres = if ($fpcBin) { Join-Path $fpcBin 'windres.exe' } else { $null }
    if ($windres -and (Test-Path -LiteralPath $windres)) {
        Write-Host 'Compiling Windows resources (icon, manifest, vendor table, version info)...'
        & $windres -i 'resources\PowerEyes.rc' -o 'resources\PowerEyes.res' -O coff
        if ($LASTEXITCODE -ne 0) { throw "windres failed with exit code $LASTEXITCODE" }
    }
    elseif (-not (Test-Path -LiteralPath 'resources\PowerEyes.res')) {
        throw 'windres.exe was not found and resources\PowerEyes.res is missing.'
    }
    else {
        Write-Warning 'windres.exe was not found; using the existing resources\PowerEyes.res.'
    }
}

Write-Host "Using Lazarus at $resolvedLazarus"
& $lazbuild "--lazarusdir=$resolvedLazarus" 'PowerEyes.lpi' '--build-mode=Release' '-B'
if ($LASTEXITCODE -ne 0) { throw "lazbuild failed with exit code $LASTEXITCODE" }

$exe = Join-Path $root 'dist\PowerEyes.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Build did not produce $exe" }

if ($fpcBin) {
    $strip = Join-Path $fpcBin 'strip.exe'
    if (Test-Path -LiteralPath $strip) {
        # FPC/LCL objects carry debug information by default; strip it from the deliverable.
        & $strip -s $exe
        if ($LASTEXITCODE -ne 0) { throw "strip failed with exit code $LASTEXITCODE" }
    }
}

Write-Host "Built $exe ($((Get-Item -LiteralPath $exe).Length) bytes)"
& $exe --version

if (-not $NoZip) {
    $versionFile = Get-Content -LiteralPath 'version.json' -Raw | ConvertFrom-Json
    $build = [int]$versionFile.build
    $total = 90 + $build
    $major = [int][math]::Floor($total / 100)
    $minor = $total % 100
    if (($minor % 10) -eq 0) {
        $version = '{0}.{1}' -f $major, ($minor / 10)
    }
    else {
        $version = '{0}.{1:00}' -f $major, $minor
    }
    $staging = Join-Path $root 'build\package'
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    Copy-Item -LiteralPath $exe -Destination $staging
    foreach ($name in @('README.md', 'LICENSE', 'NOTICE.md')) {
        if (Test-Path -LiteralPath $name) { Copy-Item -LiteralPath $name -Destination $staging }
    }
    foreach ($image in @('docs\screenshot.png', 'docs\screenshot-light.png',
                         'docs\screenshot-wifi.png', 'docs\screenshot-wifi-light.png',
                         'docs\icon.png')) {
        if (Test-Path -LiteralPath $image) {
            $destDir = Join-Path $staging 'docs'
            New-Item -ItemType Directory -Force -Path $destDir | Out-Null
            Copy-Item -LiteralPath $image -Destination $destDir
        }
    }
    $zip = Join-Path $root "dist\PowerEyes-$version-win64.zip"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $zip -CompressionLevel Optimal
    Write-Host "Packaged $zip"
}

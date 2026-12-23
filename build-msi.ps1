#requires -Version 5.1
<#
    Builds the per-machine x64 Windows Installer package:
        dist\PowerEyes-<version>-win64.msi

    Requirements
      - The Windows build inputs, produced by build.ps1 (Lazarus 4.8 / FPC).
      - WiX Toolset v3.14 (candle.exe and light.exe). Set WIX, pass -WixDir,
        install WiX Toolset in Program Files, or put candle.exe on PATH.

    Usage
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build-msi.ps1
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build-msi.ps1 -WixDir C:\Tools\wix314
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build-msi.ps1 -SkipBuild
      powershell -NoProfile -ExecutionPolicy Bypass -File .\build-msi.ps1 -SkipBuild -SkipValidation

    Unless -SkipBuild is passed, build.ps1 is run first so the executable, the
    portable ZIP and the MSI all come from the same build.

    -SkipValidation skips WiX's ICE checks for environments where the Windows
    Installer service cannot be reached. The package is still checked by
    Test-MsiPackage and can be validated separately on a normal desktop.
#>
[CmdletBinding()]
param(
    [string]$LazarusDir = $env:LAZARUS_DIR,
    [string]$WixDir = $env:WIX,
    [switch]$SkipBuild,
    [switch]$SkipValidation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

function Get-ProductVersions {
    $versionFile = Get-Content -LiteralPath (Join-Path $root 'version.json') -Raw | ConvertFrom-Json
    $build = [int]$versionFile.build
    if ($build -lt 0) { throw "version.json contains an invalid build number: $build" }

    # Product version rule: 0.9 + build / 100. Build 30 = version 1.2.
    $total = 90 + $build
    $major = [int][Math]::Floor($total / 100)
    $minor = $total % 100
    if (($minor % 10) -eq 0) {
        $version = '{0}.{1}' -f $major, ($minor / 10)
    }
    else {
        $version = '{0}.{1:00}' -f $major, $minor
    }
    return [pscustomobject]@{
        AppVersion = $version
        MsiVersion = "$version.0"
    }
}

function Resolve-WixDir([string]$Preferred) {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($Preferred) { $candidates.Add($Preferred) }
    if ($env:WIX) { $candidates.Add($env:WIX) }
    foreach ($base in @([Environment]::GetFolderPath('ProgramFilesX86'),
                         [Environment]::GetFolderPath('ProgramFiles'))) {
        if ($base) {
            foreach ($edition in @('v3.14', 'v3.11')) {
                $candidates.Add((Join-Path $base "WiX Toolset $edition\bin"))
            }
        }
    }
    $candidates.Add((Join-Path $root 'tools\wix314'))
    $onPath = Get-Command 'candle.exe' -ErrorAction SilentlyContinue
    if ($onPath) { $candidates.Add((Split-Path -Parent $onPath.Source)) }

    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        foreach ($dir in @($candidate, (Join-Path $candidate 'bin'))) {
            if ((Test-Path -LiteralPath (Join-Path $dir 'candle.exe')) -and
                (Test-Path -LiteralPath (Join-Path $dir 'light.exe'))) {
                return (Resolve-Path -LiteralPath $dir).Path
            }
        }
    }
    throw 'WiX Toolset v3 was not found. Set WIX, pass -WixDir, or install WiX Toolset v3.14.'
}

function Query-MsiScalar($database, [string]$sql) {
    $view = $database.OpenView($sql)
    $result = $null
    try {
        $view.Execute() | Out-Null
        $record = $view.Fetch()
        if ($null -ne $record) {
            $result = $record.StringData(1)
        }
    }
    finally {
        $view.Close() | Out-Null
    }
    return $result
}

function Query-MsiColumn($database, [string]$sql) {
    $view = $database.OpenView($sql)
    $values = New-Object System.Collections.Generic.List[string]
    try {
        $view.Execute() | Out-Null
        while ($true) {
            $record = $view.Fetch()
            if ($null -eq $record) { break }
            $values.Add($record.StringData(1))
        }
    }
    finally {
        $view.Close() | Out-Null
    }
    return $values
}

function Test-MsiPackage([string]$MsiPath, [string]$ExpectedVersion, [string]$ExpectedAppVersion) {
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $database = $installer.OpenDatabase($MsiPath, 0)

    $values = @{}
    foreach ($name in @('ProductName', 'ProductVersion', 'ProductCode', 'UpgradeCode', 'Manufacturer', 'ALLUSERS')) {
        $value = Query-MsiScalar $database "SELECT Value FROM Property WHERE Property = '$name'"
        if ($null -ne $value) { $value = $value.Trim() }
        $values[$name] = $value
    }

    $installFound = $false
    $directoryView = $database.OpenView('SELECT Directory, Directory_Parent, DefaultDir FROM Directory')
    try {
        $directoryView.Execute() | Out-Null
        while ($true) {
            $record = $directoryView.Fetch()
            if ($null -eq $record) { break }
            if (($record.StringData(1) -eq 'InstallFolder') -and
                ($record.StringData(2) -eq 'ProgramFiles64Folder')) {
                $longName = ($record.StringData(3) -split '\|')[-1]
                if ($longName -eq 'PowerEyes') { $installFound = $true }
            }
        }
    }
    finally {
        $directoryView.Close() | Out-Null
    }

    $files = New-Object System.Collections.Generic.List[string]
    $fileView = $database.OpenView('SELECT FileName FROM File')
    try {
        $fileView.Execute() | Out-Null
        while ($true) {
            $record = $fileView.Fetch()
            if ($null -eq $record) { break }
            $files.Add(($record.StringData(1) -split '\|')[-1])
        }
    }
    finally {
        $fileView.Close() | Out-Null
    }
    $expectedFiles = @(
        'PowerEyes.exe', 'README.md', 'LICENSE', 'NOTICE.md', 'icon.png',
        'screenshot.png', 'screenshot-light.png', 'screenshot-wifi.png',
        'screenshot-wifi-light.png'
    )
    foreach ($name in $expectedFiles) {
        if (-not $files.Contains($name)) { throw "The MSI File table is missing $name." }
    }

    $shortcuts = Query-MsiColumn $database 'SELECT Shortcut FROM Shortcut'
    foreach ($id in @('StartMenuShortcut', 'DesktopShortcut')) {
        if (-not $shortcuts.Contains($id)) { throw "The MSI Shortcut table is missing $id." }
    }

    Write-Host "MSI product:    $($values['ProductName']) $($values['ProductVersion'])"
    Write-Host "MSI product code: $($values['ProductCode'])"
    Write-Host "MSI upgrade code: $($values['UpgradeCode'])"
    if ($values['ProductName'] -ne 'PowerEyes') { throw "Unexpected ProductName: $($values['ProductName'])" }
    if ($values['Manufacturer'] -ne 'PowerEyes') { throw "Unexpected Manufacturer: $($values['Manufacturer'])" }
    if ($values['ProductVersion'] -ne $ExpectedVersion) {
        throw "MSI ProductVersion '$($values['ProductVersion'])' does not match expected '$ExpectedVersion'."
    }
    if ($values['UpgradeCode'].Trim('{', '}') -ne '9F4C4F68-3E69-4529-B863-977E6C36DD68') {
        throw "Unexpected UpgradeCode: $($values['UpgradeCode'])"
    }
    if ($values['ALLUSERS'] -ne '1') {
        throw "Expected a per-machine package (ALLUSERS=1), but ALLUSERS='$($values['ALLUSERS'])' was found."
    }
    if (-not $installFound) { throw 'The MSI default install folder is not Program Files\PowerEyes.' }

    Write-Host "App version:    $ExpectedAppVersion (MSI version $ExpectedVersion)"
}

$versions = Get-ProductVersions
$wxs = Join-Path $root 'installer\PowerEyes.wxs'
$licenseRtf = Join-Path $root 'installer\license.rtf'
$buildDir = Join-Path $root 'build\msi'
$wixobj = Join-Path $buildDir 'PowerEyes.wixobj'
$wixpdb = Join-Path $buildDir 'PowerEyes.wixpdb'
$msiStageDir = Join-Path $buildDir 'out'
$stagedMsi = Join-Path $msiStageDir 'PowerEyes.msi'
$msiName = "PowerEyes-$($versions.AppVersion)-win64.msi"
$msi = Join-Path $root "dist\$msiName"

if (-not $SkipBuild) {
    & (Join-Path $root 'build.ps1') -LazarusDir $LazarusDir
    if ($LASTEXITCODE -ne 0) { throw "Windows build failed with exit code $LASTEXITCODE." }
}

$required = @(
    'dist\PowerEyes.exe',
    'README.md',
    'LICENSE',
    'NOTICE.md',
    'resources\powereyes.ico',
    'docs\icon.png',
    'docs\screenshot.png',
    'docs\screenshot-light.png',
    'docs\screenshot-wifi.png',
    'docs\screenshot-wifi-light.png',
    'installer\PowerEyes.wxs',
    'installer\license.rtf'
)
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $relative))) {
        throw "Required build input is missing: $relative"
    }
}

$resolvedWix = Resolve-WixDir $WixDir
$candle = Join-Path $resolvedWix 'candle.exe'
$light = Join-Path $resolvedWix 'light.exe'
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $root 'dist') | Out-Null
if (Test-Path -LiteralPath $msiStageDir) { Remove-Item -LiteralPath $msiStageDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $msiStageDir | Out-Null
Remove-Item -LiteralPath $msi, $wixobj, $wixpdb, $stagedMsi -Force -ErrorAction SilentlyContinue
$env:Path = "$resolvedWix;$env:Path"

Write-Host "Using WiX at $resolvedWix"
$wixTemp = Join-Path $buildDir 'temp'
if (Test-Path -LiteralPath $wixTemp) { Remove-Item -LiteralPath $wixTemp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $wixTemp | Out-Null
$previousTemp = $env:TEMP
$previousTmp = $env:TMP
try {
    # WiX 3 uses CodeDom temp files; keep them inside the workspace so restricted
    # or redirected TEMP folders cannot break linking.
    $env:TEMP = $wixTemp
    $env:TMP = $wixTemp
    Push-Location (Join-Path $root 'installer')
    try {
        & $candle -nologo -arch x64 -ext WixUIExtension "-dProductVersion=$($versions.MsiVersion)" -out $wixobj 'PowerEyes.wxs'
        if ($LASTEXITCODE -ne 0) { throw "candle.exe failed with exit code $LASTEXITCODE." }
        $lightArgs = @('-nologo', '-ext', 'WixUIExtension', '-cultures:en-us',
                       '-b', (Join-Path $root 'installer'))
        if ($SkipValidation) { $lightArgs += '-sval' }
        $lightArgs += @('-out', $stagedMsi, '-pdbout', $wixpdb, $wixobj)
        & $light @lightArgs
        if ($LASTEXITCODE -ne 0) { throw "light.exe failed with exit code $LASTEXITCODE." }
    }
    finally {
        Pop-Location
    }
}
finally {
    $env:TEMP = $previousTemp
    $env:TMP = $previousTmp
    Remove-Item -LiteralPath $wixTemp -Recurse -Force -ErrorAction SilentlyContinue
}

# Publish the finished package from the workspace staging folder. Keeping the
# final move in PowerShell avoids WiX's own layout move failing on some ACLs.
Move-Item -LiteralPath $stagedMsi -Destination $msi -Force

Test-MsiPackage $msi $versions.MsiVersion $versions.AppVersion | Out-Null
$hash = (Get-FileHash -LiteralPath $msi -Algorithm SHA256).Hash
Write-Host ''
Write-Host "Built: $msi"
Write-Host "SHA256: $hash"

<#
.SYNOPSIS
    Adds or refreshes one plugin entry in repo.json.

.DESCRIPTION
    Reads the manifest the Dalamud SDK writes next to the build output, which already
    carries AssemblyVersion and DalamudApiLevel, and layers the catalogue-only fields
    on top (the three download links plus the icon). Because the version is copied
    from the built manifest rather than typed by hand, repo.json cannot drift from the
    DLL Dalamud actually downloads - which is the usual reason a custom repo breaks.

    Build the plugin in Release first: dotnet build -c Release

.PARAMETER ProjectDir
    The plugin project folder, e.g. ../BeastieBuddy

.PARAMETER Owner
    GitHub account hosting the releases, e.g. Destrygonn

.PARAMETER Repo
    Repository name. Defaults to the project folder name.

.PARAMETER Tag
    Release tag holding latest.zip. Defaults to "v<AssemblyVersion>".

.PARAMETER Branch
    Branch the icon is served from. Defaults to main.

.PARAMETER Testing
    Point DownloadLinkTesting at this entry while leaving the stable links alone.

.PARAMETER Verify
    Check that the download URL actually resolves before writing repo.json.

.EXAMPLE
    ./tools/Update-Plugin.ps1 -ProjectDir ../BeastieBuddy -Owner Destrygonn -Verify
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ProjectDir,
    [Parameter(Mandatory)] [string] $Owner,
    [string] $Repo,
    [string] $Tag,
    [string] $Branch = 'main',
    [string] $RepoUrl,
    [string] $IconUrl,
    [switch] $Testing,
    [switch] $Verify,
    [string] $CataloguePath = (Join-Path (Join-Path $PSScriptRoot '..') 'repo.json')
)

$ErrorActionPreference = 'Stop'

$projectPath = (Resolve-Path $ProjectDir).Path
if (-not $Repo) { $Repo = Split-Path $projectPath -Leaf }

# The SDK drops <AssemblyName>.json beside the build output, and the packaged zip in
# a subfolder of the same name. Find the manifest rather than guessing the name.
$releaseDir = Join-Path $projectPath 'bin/Release'
if (-not (Test-Path $releaseDir)) {
    throw "No Release build at $releaseDir. Run: dotnet build -c Release --project $ProjectDir"
}

$manifestFile = Get-ChildItem $releaseDir -Filter '*.json' |
    Where-Object { $_.Name -notlike '*.deps.json' } |
    Select-Object -First 1

if (-not $manifestFile) { throw "No plugin manifest found in $releaseDir." }

$manifest = Get-Content $manifestFile.FullName -Raw | ConvertFrom-Json
$internalName = $manifest.InternalName
$version = $manifest.AssemblyVersion

if (-not $internalName) { throw "$($manifestFile.Name) has no InternalName." }
if (-not $version)      { throw "$($manifestFile.Name) has no AssemblyVersion." }

$zipPath = Join-Path $releaseDir "$internalName/latest.zip"
if (-not (Test-Path $zipPath)) { throw "Expected the packaged plugin at $zipPath." }

if (-not $Tag)     { $Tag = "v$version" }
if (-not $RepoUrl) { $RepoUrl = "https://github.com/$Owner/$Repo" }

$downloadUrl = "https://github.com/$Owner/$Repo/releases/download/$Tag/latest.zip"

if (-not $IconUrl) {
    $icon = Get-ChildItem $projectPath -Filter 'icon.*' -File | Select-Object -First 1
    if ($icon) { $IconUrl = "https://raw.githubusercontent.com/$Owner/$Repo/$Branch/$($icon.Name)" }
}

if ($Verify) {
    Write-Host "Verifying $downloadUrl ..."
    try {
        Invoke-WebRequest -Uri $downloadUrl -Method Head -MaximumRedirection 5 | Out-Null
        Write-Host '  reachable.' -ForegroundColor Green
    } catch {
        throw "The release asset is not reachable yet. Create the '$Tag' release and attach latest.zip first.`n  $($_.Exception.Message)"
    }
}

# Load the existing catalogue, tolerating a missing or empty file on first run.
$entries = [System.Collections.Generic.List[object]]::new()
if (Test-Path $CataloguePath) {
    $raw = Get-Content $CataloguePath -Raw
    if ($raw.Trim()) {
        foreach ($e in @(ConvertFrom-Json $raw)) { $entries.Add($e) }
    }
}

# Start from the built manifest so every field the SDK computed carries over verbatim.
$entry = [ordered]@{}
foreach ($p in $manifest.PSObject.Properties) { $entry[$p.Name] = $p.Value }

$entry['RepoUrl']              = $RepoUrl
$entry['DownloadLinkInstall']  = $downloadUrl
$entry['DownloadLinkUpdate']   = $downloadUrl

$existing = $entries | Where-Object { $_.InternalName -eq $internalName } | Select-Object -First 1

if ($Testing) {
    # Keep whatever stable links are already published; only move the testing channel.
    if ($existing) {
        $entry['DownloadLinkInstall'] = $existing.DownloadLinkInstall
        $entry['DownloadLinkUpdate']  = $existing.DownloadLinkUpdate
        $entry['AssemblyVersion']     = $existing.AssemblyVersion
    }
    $entry['TestingAssemblyVersion'] = $version
    $entry['DownloadLinkTesting']    = $downloadUrl
} else {
    $entry['DownloadLinkTesting'] = $downloadUrl
    if ($existing -and $existing.TestingAssemblyVersion) {
        $entry['TestingAssemblyVersion'] = $existing.TestingAssemblyVersion
        $entry['DownloadLinkTesting']    = $existing.DownloadLinkTesting
    }
}

if ($IconUrl) { $entry['IconUrl'] = $IconUrl }

if ($existing) {
    $entries[$entries.IndexOf($existing)] = $entry
    $action = 'Updated'
} else {
    $entries.Add($entry)
    $action = 'Added'
}

$json = ConvertTo-Json -InputObject @($entries) -Depth 10

# Deliberately not Set-Content -Encoding utf8: on Windows PowerShell that writes a BOM,
# and a BOM makes System.Text.Json refuse the whole catalogue.
[System.IO.File]::WriteAllText(
    $CataloguePath,
    $json,
    (New-Object System.Text.UTF8Encoding $false))

Write-Host ''
Write-Host "$action $internalName $version (API $($manifest.DalamudApiLevel))" -ForegroundColor Cyan
Write-Host "  zip   $zipPath"
Write-Host "  url   $downloadUrl"
Write-Host "  entries in catalogue: $($entries.Count)"

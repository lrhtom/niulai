param(
    [Parameter(Mandatory = $true)][string]$Destination,
    [switch]$WithExportTemplates
)

$ErrorActionPreference = 'Stop'
$engineVersion = '4.7.1'
$engineFilename = "Godot_v$engineVersion-stable_win64.exe"
$engineDigest = 'c7a289051eaefb460b0106b60e9cd5bee0ef55fd102dcb2bed1eb356cf3d90a1'
New-Item -ItemType Directory -Path $Destination -Force | Out-Null
$engineArchive = Join-Path $Destination 'godot.zip'
Invoke-WebRequest -Uri "https://github.com/godotengine/godot/releases/download/$engineVersion-stable/$engineFilename.zip" -OutFile $engineArchive
if ((Get-FileHash -LiteralPath $engineArchive -Algorithm SHA256).Hash -ne $engineDigest) {
    throw 'Godot engine archive checksum mismatch.'
}
Expand-Archive -LiteralPath $engineArchive -DestinationPath $Destination -Force
$enginePath = (Resolve-Path -LiteralPath (Join-Path $Destination $engineFilename)).Path
if ($env:GITHUB_ENV) {
    Add-Content -LiteralPath $env:GITHUB_ENV -Value "GODOT_BIN=$enginePath" -Encoding utf8
}
Write-Output "Godot executable: $enginePath"

if ($WithExportTemplates) {
    $headers = @{ 'User-Agent' = 'niulai-project-setup' }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/godotengine/godot/releases/tags/$engineVersion-stable" -Headers $headers
    $templateName = "Godot_v$engineVersion-stable_export_templates.tpz"
    $asset = $release.assets | Where-Object { $_.name -eq $templateName } | Select-Object -First 1
    if (-not $asset -or $asset.digest -notmatch '^sha256:([a-f0-9]{64})$') {
        throw 'Official export template checksum was not available.'
    }
    $templateDigest = $Matches[1]
    $templateArchive = Join-Path $Destination 'templates.zip'
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $templateArchive
    if ((Get-FileHash -LiteralPath $templateArchive -Algorithm SHA256).Hash -ne $templateDigest) {
        throw 'Export template checksum mismatch.'
    }
    $templateUnpack = Join-Path $Destination 'template-unpack'
    Expand-Archive -LiteralPath $templateArchive -DestinationPath $templateUnpack -Force
    $templateTarget = Join-Path $env:APPDATA "Godot\export_templates\$engineVersion.stable"
    New-Item -ItemType Directory -Path $templateTarget -Force | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $templateUnpack 'templates') | Copy-Item -Destination $templateTarget -Recurse -Force
    Write-Output "Export templates: $templateTarget"
}

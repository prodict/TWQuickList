# Veroeffentlicht eine neue Version von TWQuickList.
#
#   .\release.ps1 -Version 2.2 -Notes "Kurz was sich geaendert hat"
#
# Setzt die Version in der .toc, kopiert ins Spiel, baut die ZIP,
# committet, taggt und legt das GitHub-Release an.

param(
    [Parameter(Mandatory = $true)][string]$Version,
    [Parameter(Mandatory = $true)][string]$Notes
)

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
$game = 'G:\World of Warcraft\_retail_\Interface\AddOns\TWQuickList'
$zip  = Join-Path (Split-Path $repo -Parent) "TWQuickList-$Version.zip"
$toc  = Join-Path $repo 'TWQuickList.toc'

# --- Version in die .toc schreiben --------------------------------------------
# WICHTIG: ohne BOM. Set-Content -Encoding utf8 schreibt in PowerShell 5.1 ein
# BOM an den Dateianfang, und das kann den .toc-Parser von WoW aus dem Tritt
# bringen. Deshalb hier explizit UTF8Encoding($false).
$text = [System.IO.File]::ReadAllText($toc)
$text = $text -replace '(?m)^## Version:.*$', "## Version: $Version"
[System.IO.File]::WriteAllText($toc, $text, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Version auf $Version gesetzt." -ForegroundColor Green

# --- Auslieferbare Dateien ----------------------------------------------------
$ship = @('TWQuickList.toc', 'TWQuickList.lua', 'Bindings.xml', 'README.md', 'CHANGELOG.md')

# --- Ins Spiel kopieren -------------------------------------------------------
if (Test-Path $game) {
    foreach ($f in $ship) { Copy-Item (Join-Path $repo $f) -Destination $game -Force }
    Write-Host "Ins Spiel kopiert." -ForegroundColor Green
} else {
    Write-Warning "Spielordner nicht gefunden, uebersprungen: $game"
}

# --- ZIP bauen ----------------------------------------------------------------
# Ueber einen Zwischenordner, damit .git, .github und Co. nicht mitwandern.
$stage = Join-Path $env:TEMP "twql-$Version"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $stage 'TWQuickList') | Out-Null
foreach ($f in $ship) { Copy-Item (Join-Path $repo $f) -Destination (Join-Path $stage 'TWQuickList') }

if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage 'TWQuickList') -DestinationPath $zip -CompressionLevel Optimal
Remove-Item $stage -Recurse -Force
Write-Host "ZIP gebaut: $zip" -ForegroundColor Green

# --- Committen, taggen, veroeffentlichen --------------------------------------
Push-Location $repo
try {
    git add -A
    git commit -m "TWQuickList $Version" -m $Notes
    git tag "v$Version"
    git push origin main --tags
    gh release create "v$Version" $zip --title "TWQuickList $Version" --notes $Notes
    Write-Host "`nRelease v$Version ist online." -ForegroundColor Green
} finally {
    Pop-Location
}

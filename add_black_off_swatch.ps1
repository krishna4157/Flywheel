$ErrorActionPreference = "Stop"

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
if (-not (Test-Path $projPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$java = [System.IO.File]::ReadAllText($projPath)

# 1. Replace the dark-grey swatch (#1A1D24) with true pure black / spotlight OFF (#000000)
$java = $java.Replace('"#1A1D24"', '"#000000"')

# 2. Keep the bottom-right palette icon visible (white) when #000000 (spotlight OFF) is selected
$java = $java.Replace(
    'colorBtn.setColorFilter(Color.parseColor(selectedFloorColorHex));',
    'colorBtn.setColorFilter("#000000".equalsIgnoreCase(selectedFloorColorHex) ? Color.WHITE : Color.parseColor(selectedFloorColorHex));'
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($projPath, $java, $utf8NoBom)
Write-Host "Updated ProjectionActivity.java: replaced last swatch with pure black / spotlight OFF (#000000)."

$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# 1. Remove the duplicate `uniform vec3 uPoolColor;` in poolMat (model.js)
$modelPath = Join-Path (Get-Location) "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}
$js = [System.IO.File]::ReadAllText($modelPath)
$js = [regex]::Replace(
    $js,
    'uniform vec3 uPoolColor;\s*\r?\n\s*uniform vec3 uPaintColor;\s*\r?\n\s*uniform vec3 uPoolColor;',
    "uniform vec3 uPaintColor;`n        uniform vec3 uPoolColor;"
)
[System.IO.File]::WriteAllText($modelPath, $js, $utf8NoBom)
Write-Host "Fixed duplicate uPoolColor in model.js!"

# Verify only 1 uPoolColor exists in poolMat
Select-String -Path $modelPath -Pattern "uniform vec3 uPoolColor"

# 2. Fix "45 min Â· 11:47 PM" encoding glitch -> Unicode escape "\u00B7" in MapplsNavAccessibilityService.java
$mapplsPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/MapplsNavAccessibilityService.java"
if (Test-Path $mapplsPath) {
    $java = [System.IO.File]::ReadAllText($mapplsPath)
    $java = [regex]::Replace($java, 'timeToGo \+ " [^"]+ " \+ eta', 'timeToGo + " \u00B7 " + eta')
    [System.IO.File]::WriteAllText($mapplsPath, $java, $utf8NoBom)
    Write-Host "Fixed middle-dot encoding in MapplsNavAccessibilityService.java!"
}

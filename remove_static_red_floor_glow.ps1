$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# Remove all three static red/paint floor glows behind the car
$js = $js.Replace(
    'floorColor += uPaintColor * exp(-dot(g, g) * 1.15) * 0.30;',
    '// removed static paint bounce glow on floor'
)
$js = $js.Replace(
    'floorColor += uPaintColor * streak * 1.1;',
    '// removed static red horizon streak on floor'
)
$js = $js.Replace(
    'floorColor += vec3(0.75, 0.07, 0.10) * exp(-rearDist * rearDist * 1.2) * mix(0.10, 0.40, uLightsOn);',
    '// removed static rear red floor glow'
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Updated: $modelJsPath"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Syntax check PASSED!"
    }
}
Write-Host "Done! Removed static red floor glows behind the car."

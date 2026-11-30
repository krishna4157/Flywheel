$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# 1. Raise pixelRatio from 1 -> min(devicePixelRatio, 1.5) for crisp floor & car edges without high heat
$js = $js.Replace(
    'this.renderer.setPixelRatio(1);',
    'this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));'
)

# 2. Remove blocky grid-aligned rNoise squares from floor & spotlight pool shaders
$js = [regex]::Replace(
    $js,
    '(?s)float rNoise\(vec2 p\)\s*\{[^}]+\}',
    "float rNoise(vec2 p) {`n    return 0.5;`n  }"
)

# Keep smooth satin showroom brightness without grain/square contrast artifacts
$js = $js.Replace(
    'floorColor *= 0.75 + 0.5 * rt.x;',
    'floorColor *= 1.0;'
)

# 3. Separate stacked floor/shadow planes slightly to prevent depth-buffer z-fighting squares under the car
$js = $js.Replace('poolMesh.position.y = 0.002;', 'poolMesh.position.y = 0.005;')
$js = $js.Replace('roadShadow.position.y = 0.003;', 'roadShadow.position.y = 0.010;')
$js = $js.Replace('shadow.position.set(0.22, 0.004, -0.15);', 'shadow.position.set(0.22, 0.014, -0.15);')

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
Write-Host "Done! Floor is now crisp (DPR up to 1.5), smooth satin (no rNoise squares), and z-fighting free."

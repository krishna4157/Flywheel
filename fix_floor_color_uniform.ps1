$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# 1. Ensure uPoolColor uniform (default warm biscuit #b39598) is inside this.floorUniforms
if ($js -notmatch 'uPoolColor\s*:\s*\{') {
    $js = [regex]::Replace(
        $js,
        '(uLightsOn\s*:\s*\{\s*value\s*:\s*0\.0\s*\},?)',
        "`$1`n      uPoolColor: { value: new THREE.Color('#b39598') },"
    )
}

# 2. Ensure window.setFloorLightColor is exposed right after this.floorUniforms = { ... };
if ($js -notmatch 'window\.setFloorLightColor') {
    $js = [regex]::Replace(
        $js,
        '(const floorGeom\s*=)',
        "window.__vf7FloorUniforms = this.floorUniforms;`n    window.setFloorLightColor = (hex) => { if (window.__vf7FloorUniforms && window.__vf7FloorUniforms.uPoolColor) { window.__vf7FloorUniforms.uPoolColor.value.set(hex); } };`n    `$1"
    )
}

# 3. Ensure uniform vec3 uPoolColor; is declared in poolMat fragmentShader (the one containing vec3 tint = uPoolColor;)
#    Remove any accidental duplicate first, then insert cleanly right after ${roadNoiseGLSL} inside poolMat
$js = [regex]::Replace(
    $js,
    '(const poolMat\s*=\s*new THREE\.ShaderMaterial\(\{[\s\S]*?\$\{roadNoiseGLSL\}\r?\n)(?!\s*uniform vec3 uPoolColor;)',
    "`$1        uniform vec3 uPoolColor;`n"
)

# 4. Also ensure floorFragmentShader declares uniform vec3 uPoolColor;
$js = [regex]::Replace(
    $js,
    '(const floorFragmentShader\s*=\s*`[\s\S]*?uniform vec3 uPaintColor;\r?\n)(?!\s*uniform vec3 uPoolColor;)',
    "`$1  uniform vec3 uPoolColor;`n"
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Updated: $modelJsPath"

Write-Host "--- Verifying uPoolColor in model.js ---"
Select-String -Path $fullPath -Pattern "uPoolColor|setFloorLightColor"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) { Write-Host "Syntax check PASSED!" }
}

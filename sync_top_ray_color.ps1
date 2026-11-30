$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# 1. Let the top studio ray show the full chosen color instead of 65% white washout
$js = $js.Replace(
    'gl_FragColor = vec4(mix(vec3(1.0), uColor, 0.35), a);',
    'gl_FragColor = vec4(mix(vec3(1.0), uColor, 0.85), a);'
)

# 2. Match initial studio ray default color to warm biscuit (#b39598)
$js = $js.Replace(
    'uColor: { value: new THREE.Color(0xf4efef) },',
    "uColor: { value: new THREE.Color('#b39598') },"
)

# 3. Expose scene + studioRayUniforms and update both floor spotlight AND top studio ray in window.setFloorLightColor(hex)
$js = $js.Replace(
    'window.__vf7FloorUniforms = this.floorUniforms;',
    'window.__vf7Scene = this.scene; window.__vf7FloorUniforms = this.floorUniforms;'
)

$js = [regex]::Replace(
    $js,
    'window\.setFloorLightColor\s*=\s*\(hex\)\s*=>\s*\{[^\r\n]+\};',
    'window.setFloorLightColor = (hex) => { const isOff = String(hex).toLowerCase() === "#000000"; if (window.__vf7FloorUniforms && window.__vf7FloorUniforms.uPoolColor) { window.__vf7FloorUniforms.uPoolColor.value.set(hex); } if (window.__vf7StudioRayUniforms && window.__vf7StudioRayUniforms.uColor) { window.__vf7StudioRayUniforms.uColor.value.set(hex); } if (window.__vf7Scene) { window.__vf7Scene.traverse((obj) => { if (obj.isMesh && obj.material && obj.material.fragmentShader === studioBeamFragmentShader) { obj.visible = !isOff; if (obj.material.uniforms && obj.material.uniforms.uColor) { obj.material.uniforms.uColor.value.set(hex); } } }); } };'
)

if ($js -notmatch '__vf7StudioRayUniforms') {
    $js = $js.Replace(
        '    const studioRayMaterial = new THREE.ShaderMaterial({',
        "    window.__vf7StudioRayUniforms = this.studioRayUniforms;`n    const studioRayMaterial = new THREE.ShaderMaterial({"
    )
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Updated: $modelJsPath"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) { Write-Host "Syntax check PASSED!" }
}
Write-Host "Done! Overhead studio ray now syncs to the chosen floor focus light color (and turns off for #000000)."

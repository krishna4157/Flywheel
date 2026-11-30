$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

if ($js -match 'uWaveProgress') {
    Write-Host "Wave color transition already present in model.js"
    exit 0
}

# 1. Add uPrevPoolColor and uWaveProgress uniforms to this.floorUniforms
$js = $js.Replace(
    "uPoolColor: { value: new THREE.Color('#b39598') },",
    "uPoolColor: { value: new THREE.Color('#b39598') },`n      uPrevPoolColor: { value: new THREE.Color('#b39598') },`n      uWaveProgress: { value: 1.0 },"
)

# 2. Add wave uniforms + radial wave blend to floorFragmentShader
$js = $js.Replace(
    "  uniform vec3 uPaintColor;`n  uniform vec3 uPoolColor;",
    "  uniform vec3 uPaintColor;`n  uniform vec3 uPoolColor;`n  uniform vec3 uPrevPoolColor;`n  uniform float uWaveProgress;"
)
$js = $js.Replace(
    "  uniform vec3 uPaintColor;`r`n  uniform vec3 uPoolColor;",
    "  uniform vec3 uPaintColor;`r`n  uniform vec3 uPoolColor;`r`n  uniform vec3 uPrevPoolColor;`r`n  uniform float uWaveProgress;"
)
$js = $js.Replace(
    '    floorColor += uPoolColor * 0.16 * pool;  // tinted studio pool',
    "    float wf = uWaveProgress * 1.6;`n    vec3 wavePoolCol = mix(uPrevPoolColor, uPoolColor, 1.0 - smoothstep(wf - 0.40, wf, r));`n    floorColor += wavePoolCol * 0.16 * pool;  // tinted studio pool"
)
$js = $js.Replace(
    '    floorColor += mix(vec3(0.150, 0.150, 0.165), uPoolColor * 0.24, 0.65) * core;  // tinted hotspot',
    '    floorColor += mix(vec3(0.150, 0.150, 0.165), wavePoolCol * 0.24, 0.65) * core;  // tinted hotspot'
)

# 3. Add wave uniforms + radial wave blend to poolMat fragmentShader
$js = $js.Replace(
    "        uniform vec3 uPaintColor;`n        uniform vec3 uPoolColor;",
    "        uniform vec3 uPaintColor;`n        uniform vec3 uPoolColor;`n        uniform vec3 uPrevPoolColor;`n        uniform float uWaveProgress;"
)
$js = $js.Replace(
    "        uniform vec3 uPaintColor;`r`n        uniform vec3 uPoolColor;",
    "        uniform vec3 uPaintColor;`r`n        uniform vec3 uPoolColor;`r`n        uniform vec3 uPrevPoolColor;`r`n        uniform float uWaveProgress;"
)
$js = $js.Replace(
    '          vec3 tint = uPoolColor;',
    "          float waveFront = uWaveProgress * 1.38;`n          float waveMix = 1.0 - smoothstep(waveFront - 0.36, waveFront, r);`n          vec3 tint = mix(uPrevPoolColor, uPoolColor, waveMix);"
)

# 4. Animate window.setFloorLightColor(hex) with a smooth 1.1s radial wave + ray crossfade
$waveFn = @'
window.setFloorLightColor = (hex) => {
      const fu = window.__vf7FloorUniforms;
      if (!fu || !fu.uPoolColor) return;
      const targetHex = String(hex || '#b39598');
      const targetColor = new THREE.Color(targetHex);
      if (fu.uPoolColor.value.equals(targetColor) && (!fu.uWaveProgress || fu.uWaveProgress.value >= 0.99)) return;

      const isOff = targetHex.toLowerCase() === '#000000';
      if (window.__vf7WaveRaf) cancelAnimationFrame(window.__vf7WaveRaf);

      // Snapshot current color as wave origin
      const startFloorColor = fu.uPoolColor.value.clone();
      if (fu.uPrevPoolColor) fu.uPrevPoolColor.value.copy(startFloorColor);
      fu.uPoolColor.value.copy(targetColor);
      if (fu.uWaveProgress) fu.uWaveProgress.value = 0.0;

      const startRayColor = (window.__vf7StudioRayUniforms && window.__vf7StudioRayUniforms.uColor)
        ? window.__vf7StudioRayUniforms.uColor.value.clone()
        : startFloorColor.clone();

      const startTs = performance.now();
      const durationMs = 1100;

      const stepWave = (now) => {
        const raw = Math.min(1.0, (now - startTs) / durationMs);
        const eased = 1.0 - Math.pow(1.0 - raw, 3.0);
        if (fu.uWaveProgress) fu.uWaveProgress.value = eased;

        const lerpedRay = startRayColor.clone().lerp(targetColor, eased);
        if (window.__vf7StudioRayUniforms && window.__vf7StudioRayUniforms.uColor) {
          window.__vf7StudioRayUniforms.uColor.value.copy(lerpedRay);
        }
        if (window.__vf7Scene) {
          window.__vf7Scene.traverse((obj) => {
            if (obj.isMesh && obj.material && obj.material.fragmentShader === studioBeamFragmentShader) {
              obj.visible = !(isOff && raw >= 0.98);
              if (obj.material.uniforms && obj.material.uniforms.uColor) {
                obj.material.uniforms.uColor.value.copy(lerpedRay);
              }
            }
          });
        }

        if (raw < 1.0) {
          window.__vf7WaveRaf = requestAnimationFrame(stepWave);
        } else {
          window.__vf7WaveRaf = null;
        }
      };

      window.__vf7WaveRaf = requestAnimationFrame(stepWave);
    };
'@

$js = [regex]::Replace(
    $js,
    'window\.setFloorLightColor\s*=\s*\(hex\)\s*=>\s*\{[^\r\n]+\};',
    $waveFn
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Updated: $modelJsPath"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) { Write-Host "Syntax check PASSED!" }
}
Write-Host "Done! Floor spotlight & overhead ray now transition with a smooth 1.1s radial wave."

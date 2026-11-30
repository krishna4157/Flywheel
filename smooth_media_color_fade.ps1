$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ==============================================================================
# 1. Debounce pause/buffering transitions in MediaControlsWidget.java
#    - Holds current album color during track-skip buffering (no white flash!)
#    - Smoothly reverts to saved color only after 1.2s of genuine pause/stop
# ==============================================================================

$mcwPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
if (-not (Test-Path $mcwPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$mcw = [System.IO.File]::ReadAllText($mcwPath)

if ($mcw -notmatch 'pendingRevertLightTask') {
    $mcw = $mcw.Replace(
        '    private boolean lastSessionPlaying = false;',
        "    private boolean lastSessionPlaying = false;`n    private final Runnable pendingRevertLightTask = () -> { if (!lastSessionPlaying && context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.setDynamicMediaLightColor(null); };"
    )

    # Treat buffering (during Next/Prev skip) as still active so it never flashes default color
    $mcw = $mcw.Replace(
        '        lastSessionPlaying = session.isPlaying();',
        '        lastSessionPlaying = session.isPlaying() || session.isLoading();'
    )

    # Replace immediate syncFloorLightWithMedia with debounced revert (instant apply for new art, 1.2s debounce for pause)
    $oldSync = @'
    private void syncFloorLightWithMedia() {
        if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) {
            pa.setDynamicMediaLightColor(lastSessionPlaying ? lastExtractedArtHex : null);
        }
    }
'@
    $newSync = @'
    private void syncFloorLightWithMedia() {
        handler.removeCallbacks(pendingRevertLightTask);
        if (lastSessionPlaying) {
            if (lastExtractedArtHex != null && context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) {
                pa.setDynamicMediaLightColor(lastExtractedArtHex);
            }
        } else {
            // Wait 1.2s before reverting so Next/Prev track buffering never flashes white
            handler.postDelayed(pendingRevertLightTask, 1200);
        }
    }
'@
    if ($mcw.Contains($oldSync)) {
        $mcw = $mcw.Replace($oldSync, $newSync)
    } else {
        $mcw = $mcw.Replace($oldSync.Replace("`r`n", "`n"), $newSync)
    }

    # Don't wipe lastExtractedArtHex during transient null metadata while skipping tracks
    $mcw = $mcw.Replace(
        'if (metadata == null) { lastExtractedArtHex = null; syncFloorLightWithMedia(); return; }',
        'if (metadata == null) { syncFloorLightWithMedia(); return; }'
    )

    [System.IO.File]::WriteAllText($mcwPath, $mcw, $utf8NoBom)
    Write-Host "Updated: MediaControlsWidget.java (eliminated Next/Prev buffering flash)"
}

# ==============================================================================
# 2. Upgrade window.setFloorLightColor in model.js to a silky 1.4s fade+wave
#    tracking the exact live mid-transition color so rapid changes never snap
# ==============================================================================

$modelPath = Join-Path (Get-Location) "app/src/main/assets/homescreen/model.js"
$js = [System.IO.File]::ReadAllText($modelPath)

$newWaveFn = @'
window.setFloorLightColor = (hex) => {
      const fu = window.__vf7FloorUniforms;
      if (!fu || !fu.uPoolColor) return;
      const targetHex = String(hex || '#b39598');
      const targetColor = new THREE.Color(targetHex);
      if (window.__vf7TargetHex === targetHex) return;
      window.__vf7TargetHex = targetHex;

      const isOff = targetHex.toLowerCase() === '#000000';
      if (window.__vf7WaveRaf) cancelAnimationFrame(window.__vf7WaveRaf);

      // Start smoothly from the exact currently rendered color (never snaps mid-fade)
      const currentCol = window.__vf7LiveColor
        ? window.__vf7LiveColor.clone()
        : fu.uPoolColor.value.clone();

      if (fu.uPrevPoolColor) fu.uPrevPoolColor.value.copy(currentCol);
      fu.uPoolColor.value.copy(targetColor);
      if (fu.uWaveProgress) fu.uWaveProgress.value = 0.0;

      const startRayColor = (window.__vf7StudioRayUniforms && window.__vf7StudioRayUniforms.uColor)
        ? window.__vf7StudioRayUniforms.uColor.value.clone()
        : currentCol.clone();

      const startTs = performance.now();
      const durationMs = 1400;

      const stepWave = (now) => {
        const raw = Math.min(1.0, (now - startTs) / durationMs);
        // Silky S-curve (ease-in-out cubic)
        const eased = raw < 0.5
          ? 4.0 * raw * raw * raw
          : 1.0 - Math.pow(-2.0 * raw + 2.0, 3.0) / 2.0;

        if (fu.uWaveProgress) fu.uWaveProgress.value = eased;

        const liveCol = currentCol.clone().lerp(targetColor, eased);
        window.__vf7LiveColor = liveCol;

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
    '(?s)window\.setFloorLightColor\s*=\s*\(hex\)\s*=>\s*\{.*?window\.__vf7WaveRaf = requestAnimationFrame\(stepWave\);\s*\};',
    $newWaveFn
)

# Make the wave feather wider and softer (0.65 soft fade band) so it reads as a silky smooth fade wave
$js = $js.Replace(
    'float waveMix = 1.0 - smoothstep(waveFront - 0.36, waveFront, r);',
    'float waveMix = 1.0 - smoothstep(waveFront - 0.72, waveFront, r);'
)
$js = $js.Replace(
    'float waveFront = uWaveProgress * 1.38;',
    'float waveFront = uWaveProgress * 1.75;'
)

[System.IO.File]::WriteAllText($modelPath, $js, $utf8NoBom)
Write-Host "Updated: model.js (silky 1.4s S-curve fade wave with mid-transition continuity)"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $modelPath
    if ($LASTEXITCODE -eq 0) { Write-Host "Syntax check PASSED!" }
}

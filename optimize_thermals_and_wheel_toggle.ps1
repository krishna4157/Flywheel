$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Add crisp Wheel icon (res/drawable/ic_wheel_spin.xml)
# ==============================================================================

Write-Utf8File "app/src/main/res/drawable/ic_wheel_spin.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM12,4c3.72,0 6.85,2.55 7.74,6h-4.08c-0.55,-1.18 -1.75,-2 -3.16,-2h-1c-1.41,0 -2.61,0.82 -3.16,2H4.26C5.15,6.55 8.28,4 12,4zM12,10c1.1,0 2,0.9 2,2s-0.9,2 -2,2 -2,-0.9 -2,-2 0.9,-2 2,-2zM4.26,14h3.95c0.45,1.25 1.48,2.21 2.79,2.57v3.37C7.6,19.51 4.93,17.16 4.26,14zM13,19.94v-3.37c1.31,-0.36 2.34,-1.32 2.79,-2.57h3.95C19.07,17.16 16.4,19.51 13,19.94z" />
</vector>
'@

# ==============================================================================
# 2. Add small Liquid Glass wheel toggle to bottom-right of activity_projection.xml
# ==============================================================================

$apPath = "app/src/main/res/layout/activity_projection.xml"
$apText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $apPath))

if ($apText -notmatch 'wheel_toggle_glass') {
    $wheelToggleXml = @'
            <!-- Right: Small Liquid Glass Wheel Rotation Toggle (homescreen only) -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/wheel_toggle_glass"
                android:layout_width="48dp"
                android:layout_height="48dp"
                android:layout_gravity="end|center_vertical"
                app:cornerRadius="24dp"
                app:glassMaterial="clear"
                app:refractionHeight="12dp"
                app:bevelWidth="22dp"
                app:refractionFalloff="2.0"
                app:dispersionStrength="0.14"
                app:sensorHighlight="false"
                app:adaptiveTint="false"
                app:glassTint="#1A000000">

                <ImageButton
                    android:id="@+id/wheel_toggle_button"
                    android:layout_width="match_parent"
                    android:layout_height="match_parent"
                    android:padding="11dp"
                    android:scaleType="centerInside"
                    android:src="@drawable/ic_wheel_spin"
                    android:alpha="0.45"
                    android:background="@android:color/transparent"
                    android:contentDescription="Toggle wheel rotation" />

            </com.example.liquidglass.LiquidGlassView>

            <!-- Hidden legacy widgets preserved so ProjectionActivity bindings remain null-safe -->
'@
    $apText = $apText.Replace(
        '            <!-- Hidden legacy widgets preserved so ProjectionActivity bindings remain null-safe -->',
        $wheelToggleXml
    )
    Write-Utf8File $apPath $apText
} else {
    Write-Host "wheel_toggle_glass already present in activity_projection.xml"
}

# ==============================================================================
# 3. Update Three.js homescreen (main.js & model.js):
#    - Wheel rotation starts OFF by default (saves GPU & heat)
#    - Reduce wheel rotation speed (~40% of previous speed for smooth slow roll)
#    - Cap WebGL pixelRatio to 1.0 and FPS to ~30 fps (matches VF7 30Hz stream)
# ==============================================================================

$mainJsPath = "app/src/main/assets/homescreen/main.js"
if (Test-Path $mainJsPath) {
    $mainJs = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mainJsPath))
    $mainJs = $mainJs.Replace('state.moving = vehicle.setMoving(true);', 'state.moving = vehicle.setMoving(false);')
    Write-Utf8File $mainJsPath $mainJs
}

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (Test-Path $modelJsPath) {
    $modelJs = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $modelJsPath))

    # Cap pixelRatio to 1.0 (huge GPU/thermal win on high-DPI virtual displays)
    $modelJs = $modelJs -replace 'setPixelRatio\([^\)]+\)', 'setPixelRatio(1)'

    # Slow down wheel rotation speed (~40% of previous speed)
    if ($modelJs -notmatch '/\* slow-wheel \*/') {
        $modelJs = $modelJs -replace '(wheelSpeed\s*=\s*)([0-9.]+)', '${1}/* slow-wheel */ ($2 * 0.4)'
        $modelJs = $modelJs -replace '(\.rotation\.x\s*[+-]=\s*)([^\r\n;]+)', '${1}/* slow-wheel */ (($2) * 0.4)'
        $modelJs = $modelJs -replace '(\.rotation\.z\s*[+-]=\s*)([^\r\n;]+)', '${1}/* slow-wheel */ (($2) * 0.4)'
    }

    # Cap render loop to ~30fps (33ms interval) matching the VF7 30Hz display
    if ($modelJs -notmatch '_lastRenderTs') {
        $modelJs = $modelJs -replace '(requestAnimationFrame\([^\)]+\);\s*\r?\n)', "`$1    const _nowTs = performance.now(); if (this._lastRenderTs && (_nowTs - this._lastRenderTs) < 33) return; this._lastRenderTs = _nowTs;`n"
    }

    Write-Utf8File $modelJsPath $modelJs
}

# ==============================================================================
# 4. Update ProjectionActivity.java:
#    - Wire wheel_toggle_button + wheel_toggle_glass
#    - Pause 3D WebView & dynamic glass redraws whenever an app is open
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

if ($projText -notmatch 'wheelsMoving') {
    # Add wheel_toggle_glass into glassIds
    if ($projText -notmatch 'R\.id\.wheel_toggle_glass') {
        $projText = $projText.Replace(
            '                R.id.dock_glass_pill',
            "                R.id.dock_glass_pill,`n                R.id.wheel_toggle_glass"
        )
    }

    # Turn off sensorHighlight on glass pills (saves gravity sensor + shader rebuild overhead in car mount)
    $projText = $projText.Replace(
        '                glass.setCollectFrameStats(false);',
        "                glass.setCollectFrameStats(false);`n                glass.setEnableSensorHighlight(false);"
    )

    # Add wheel toggle field & click listener
    $wheelSetup = @'
        View homeBtn = findViewById(R.id.home_button);
        if (homeBtn != null) {
            homeBtn.setOnClickListener(v -> goToLauncherHome());
        }

        ImageButton wheelBtn = findViewById(R.id.wheel_toggle_button);
        if (wheelBtn != null) {
            wheelBtn.setOnClickListener(v -> {
                wheelsMoving = !wheelsMoving;
                wheelBtn.setAlpha(wheelsMoving ? 1.0f : 0.45f);
                wheelBtn.setColorFilter(wheelsMoving ? Color.parseColor("#7CE4FF") : Color.WHITE);
                if (homeScreenWebView != null) {
                    homeScreenWebView.evaluateJavascript("window.vehicleScene?.setMoving?.(" + wheelsMoving + ")", null);
                }
            });
        }
'@
    $projText = $projText.Replace(
        "        View homeBtn = findViewById(R.id.home_button);`r`n        if (homeBtn != null) {`r`n            homeBtn.setOnClickListener(v -> goToLauncherHome());`r`n        }",
        $wheelSetup
    )
    $projText = $projText.Replace(
        "        View homeBtn = findViewById(R.id.home_button);`n        if (homeBtn != null) {`n            homeBtn.setOnClickListener(v -> goToLauncherHome());`n        }",
        $wheelSetup
    )

    $projText = $projText.Replace(
        '    private boolean isHomescreenFocused = true;',
        "    private boolean isHomescreenFocused = true;`n    private boolean wheelsMoving = false;"
    )

    # Pause 3D WebView & dynamic glass redraws when opening an app; resume when returning to homescreen
    $projText = $projText.Replace(
        '        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);',
        "        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);`n        View wheelGlass = findViewById(R.id.wheel_toggle_glass);`n        if (wheelGlass != null) wheelGlass.setVisibility(View.VISIBLE);`n        setGlassDynamicEnabled(true);`n        if (homeScreenWebView != null) { homeScreenWebView.onResume(); homeScreenWebView.evaluateJavascript(`"window.vehicleScene?.resume?.()`", null); }"
    )
    $projText = $projText.Replace(
        '        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);',
        "        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);`n        View wheelGlass = findViewById(R.id.wheel_toggle_glass);`n        if (wheelGlass != null) wheelGlass.setVisibility(View.GONE);`n        setGlassDynamicEnabled(false);`n        if (homeScreenWebView != null) { homeScreenWebView.evaluateJavascript(`"window.vehicleScene?.pause?.()`", null); homeScreenWebView.onPause(); }"
    )

    $helperDynamic = @'
    private void setGlassDynamicEnabled(boolean enabled) {
        int[] ids = new int[] {
                R.id.media_controls,
                R.id.volume_glass_pill,
                R.id.dock_glass_pill,
                R.id.wheel_toggle_glass
        };
        for (int id : ids) {
            View v = findViewById(id);
            if (v instanceof LiquidGlassView g) {
                g.setEnableDynamicBackground(enabled);
            }
        }
    }

    private void goToLauncherHome() {
'@
    $projText = $projText.Replace('    private void goToLauncherHome() {', $helperDynamic)

    Write-Utf8File $projPath $projText
} else {
    Write-Host "Wheel toggle and thermal optimizations already present in ProjectionActivity.java"
}

Write-Host ""
Write-Host "Done! Added small Liquid Glass wheel toggle (starts OFF, slower 0.4x speed) + 30fps/DPR=1 cap + background 3D/glass pause when apps are open."

$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Add crisp palette / spotlight icon (res/drawable/ic_floor_light_color.xml)
# ==============================================================================

Write-Utf8File "app/src/main/res/drawable/ic_floor_light_color.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M12,3c-4.97,0 -9,4.03 -9,9 0,4.97 4.03,9 9,9 0.83,0 1.5,-0.67 1.5,-1.5 0,-0.39 -0.15,-0.74 -0.39,-1.01 -0.23,-0.26 -0.38,-0.61 -0.38,-0.99 0,-0.83 0.67,-1.5 1.5,-1.5H16c2.76,0 5,-2.24 5,-5 0,-4.42 -4.03,-8 -9,-8zM6.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S5.67,9 6.5,9 8,9.67 8,10.5 7.33,12 6.5,12zM9.5,8C8.67,8 8,7.33 8,6.5S8.67,5 9.5,5s1.5,0.67 1.5,1.5S10.33,8 9.5,8zM14.5,8c-0.83,0 -1.5,-0.67 -1.5,-1.5S13.67,5 14.5,5s1.5,0.67 1.5,1.5S15.33,8 14.5,8zM17.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S16.67,9 17.5,9s1.5,0.67 1.5,1.5 -0.67,1.5 -1.5,1.5z" />
</vector>
'@

# ==============================================================================
# 2. Create Liquid Glass Color Selection Panel (res/layout/layout_floor_color_picker.xml)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/layout_floor_color_picker.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<com.example.liquidglass.LiquidGlassView xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    app:cornerRadius="26dp"
    app:glassMaterial="clear"
    app:refractionHeight="14dp"
    app:bevelWidth="26dp"
    app:refractionFalloff="2.0"
    app:dispersionStrength="0.16"
    app:sensorHighlight="false"
    app:adaptiveTint="false"
    app:glassTint="#4D000000">

    <LinearLayout
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:orientation="vertical"
        android:gravity="center_horizontal"
        android:paddingHorizontal="22dp"
        android:paddingVertical="18dp">

        <TextView
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text="Floor Focus Light"
            android:textColor="#FFFFFFFF"
            android:textSize="16sp"
            android:textStyle="bold"
            android:letterSpacing="0.02"
            android:layout_marginBottom="14dp" />

        <LinearLayout
            android:id="@+id/floor_color_row_1"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="horizontal"
            android:gravity="center"
            android:layout_marginBottom="12dp" />

        <LinearLayout
            android:id="@+id/floor_color_row_2"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="horizontal"
            android:gravity="center"
            android:layout_marginBottom="16dp" />

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="horizontal"
            android:gravity="center">

            <TextView
                android:id="@+id/floor_color_cancel"
                android:layout_width="96dp"
                android:layout_height="38dp"
                android:gravity="center"
                android:text="Cancel"
                android:textColor="#CCFFFFFF"
                android:textSize="14sp"
                android:textStyle="bold"
                android:layout_marginEnd="12dp"
                android:clickable="true"
                android:focusable="true" />

            <TextView
                android:id="@+id/floor_color_ok"
                android:layout_width="96dp"
                android:layout_height="38dp"
                android:gravity="center"
                android:text="OK"
                android:textColor="#FF000000"
                android:textSize="14sp"
                android:textStyle="bold"
                android:clickable="true"
                android:focusable="true" />

        </LinearLayout>

    </LinearLayout>

</com.example.liquidglass.LiquidGlassView>
'@

# ==============================================================================
# 3. Add floor_color_glass button beside wheel_toggle_glass + color picker panel
#    to activity_projection.xml
# ==============================================================================

$apPath = "app/src/main/res/layout/activity_projection.xml"
$apText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $apPath))

if ($apText -notmatch 'floor_color_glass') {
    $colorBtnXml = @'
            <!-- Right: Small Liquid Glass Floor Focus Light Color Button (next to wheel toggle) -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/floor_color_glass"
                android:layout_width="48dp"
                android:layout_height="48dp"
                android:layout_gravity="end|center_vertical"
                android:layout_marginEnd="58dp"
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
                    android:id="@+id/floor_color_button"
                    android:layout_width="match_parent"
                    android:layout_height="match_parent"
                    android:padding="11dp"
                    android:scaleType="centerInside"
                    android:src="@drawable/ic_floor_light_color"
                    android:alpha="0.85"
                    android:background="@android:color/transparent"
                    android:contentDescription="Change floor focus light color" />

            </com.example.liquidglass.LiquidGlassView>

            <!-- Right: Small Liquid Glass Wheel Rotation Toggle (homescreen only) -->
'@
    $apText = $apText.Replace(
        '            <!-- Right: Small Liquid Glass Wheel Rotation Toggle (homescreen only) -->',
        $colorBtnXml
    )
}

if ($apText -notmatch 'floor_color_panel') {
    $panelXml = @'
        <!-- Floating Liquid Glass Floor Focus Light Color Picker Panel -->
        <include
            android:id="@+id/floor_color_panel"
            layout="@layout/layout_floor_color_picker"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_gravity="center"
            android:visibility="gone" />

        <!-- Floating Liquid Glass Media Card: ONLY visible on 3D car launcher screen -->
'@
    $apText = $apText.Replace(
        '        <!-- Floating Liquid Glass Media Card: ONLY visible on 3D car launcher screen -->',
        $panelXml
    )
}

Write-Utf8File $apPath $apText

# ==============================================================================
# 4. Update model.js to support dynamic uPoolColor + window.setFloorLightColor(hex)
# ==============================================================================

$modelJsPath = "app/src/main/assets/homescreen/model.js"
$modelFullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($modelFullPath)

if ($js -notmatch 'uPoolColor') {
    # 4a. Declare uPoolColor in floorFragmentShader and tint the floor pool/core
    $js = $js.Replace(
        '  uniform vec3 uPaintColor;',
        "  uniform vec3 uPaintColor;`n  uniform vec3 uPoolColor;"
    )
    $js = $js.Replace(
        '    floorColor += vec3(0.105, 0.110, 0.125) * pool;  // soft grey pool',
        '    floorColor += uPoolColor * 0.16 * pool;  // tinted studio pool'
    )
    $js = $js.Replace(
        '    floorColor += vec3(0.150, 0.150, 0.165) * core;  // brighter hotspot under the key light',
        '    floorColor += mix(vec3(0.150, 0.150, 0.165), uPoolColor * 0.24, 0.65) * core;  // tinted hotspot'
    )

    # 4b. Add uPoolColor to this.floorUniforms and expose window.setFloorLightColor(hex)
    $js = $js.Replace(
        "      uLightsOn: { value: 0.0 },`r`n    };",
        "      uLightsOn: { value: 0.0 },`r`n      uPoolColor: { value: new THREE.Color('#b39598') },`r`n    };`r`n    window.__vf7FloorUniforms = this.floorUniforms;`r`n    window.setFloorLightColor = (hex) => { if (window.__vf7FloorUniforms && window.__vf7FloorUniforms.uPoolColor) { window.__vf7FloorUniforms.uPoolColor.value.set(hex); } };"
    )
    $js = $js.Replace(
        "      uLightsOn: { value: 0.0 },`n    };",
        "      uLightsOn: { value: 0.0 },`n      uPoolColor: { value: new THREE.Color('#b39598') },`n    };`n    window.__vf7FloorUniforms = this.floorUniforms;`n    window.setFloorLightColor = (hex) => { if (window.__vf7FloorUniforms && window.__vf7FloorUniforms.uPoolColor) { window.__vf7FloorUniforms.uPoolColor.value.set(hex); } };"
    )

    # 4c. Declare uPoolColor in poolMat fragmentShader and drive tint from uPoolColor
    $js = $js.Replace(
        "        `${roadNoiseGLSL}`r`n",
        "        `${roadNoiseGLSL}`r`n        uniform vec3 uPoolColor;`r`n"
    )
    $js = $js.Replace(
        "        `${roadNoiseGLSL}`n",
        "        `${roadNoiseGLSL}`n        uniform vec3 uPoolColor;`n"
    )
    $js = $js.Replace(
        'vec3 tint = vec3(0.702, 0.584, 0.596);   // #b39598',
        'vec3 tint = uPoolColor;'
    )

    Write-Utf8File $modelJsPath $js
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if ($nodeCmd) {
        & node --check $modelFullPath
        if ($LASTEXITCODE -eq 0) { Write-Host "model.js syntax check PASSED!" }
    }
} else {
    Write-Host "uPoolColor already present in model.js"
}

# ==============================================================================
# 5. Wire floor_color_button + floor_color_panel in ProjectionActivity.java
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

if ($projText -notmatch 'setupFloorColorPicker') {
    # Add floor_color_glass & floor_color_panel to glassIds
    $projText = $projText.Replace(
        '                R.id.wheel_toggle_glass',
        "                R.id.wheel_toggle_glass,`n                R.id.floor_color_glass,`n                R.id.floor_color_panel"
    )

    # Hide/show floor_color_glass & close picker panel when switching apps/homescreen
    $projText = $projText.Replace(
        '        if (wheelGlass != null) wheelGlass.setVisibility(View.VISIBLE);',
        "        if (wheelGlass != null) wheelGlass.setVisibility(View.VISIBLE);`n        View floorColorGlass = findViewById(R.id.floor_color_glass);`n        if (floorColorGlass != null) floorColorGlass.setVisibility(View.VISIBLE);"
    )
    $projText = $projText.Replace(
        '        if (wheelGlass != null) wheelGlass.setVisibility(View.GONE);',
        "        if (wheelGlass != null) wheelGlass.setVisibility(View.GONE);`n        View floorColorGlass = findViewById(R.id.floor_color_glass);`n        if (floorColorGlass != null) floorColorGlass.setVisibility(View.GONE);`n        View floorColorPanel = findViewById(R.id.floor_color_panel);`n        if (floorColorPanel != null) floorColorPanel.setVisibility(View.GONE);"
    )

    # Call setupFloorColorPicker() right after wheel_toggle_button setup
    $projText = $projText.Replace(
        '        ImageButton wheelBtn = findViewById(R.id.wheel_toggle_button);',
        "        setupFloorColorPicker();`n        ImageButton wheelBtn = findViewById(R.id.wheel_toggle_button);"
    )

    # Add fields & setupFloorColorPicker() helper right before setGlassDynamicEnabled
    $pickerJava = @'
    private String selectedFloorColorHex = "#B39598";
    private String pendingFloorColorHex = "#B39598";
    private final java.util.List<View> floorSwatchViews = new java.util.ArrayList<>();

    private void setupFloorColorPicker() {
        android.content.SharedPreferences prefs = getSharedPreferences("flywheel_prefs", MODE_PRIVATE);
        selectedFloorColorHex = prefs.getString("floor_light_color", "#B39598");
        pendingFloorColorHex = selectedFloorColorHex;

        ImageButton colorBtn = findViewById(R.id.floor_color_button);
        View panel = findViewById(R.id.floor_color_panel);
        android.widget.LinearLayout row1 = findViewById(R.id.floor_color_row_1);
        android.widget.LinearLayout row2 = findViewById(R.id.floor_color_row_2);
        TextView cancelBtn = findViewById(R.id.floor_color_cancel);
        TextView okBtn = findViewById(R.id.floor_color_ok);

        if (colorBtn != null) {
            colorBtn.setColorFilter(Color.parseColor(selectedFloorColorHex));
            colorBtn.setOnClickListener(v -> {
                if (panel == null) return;
                if (panel.getVisibility() == View.VISIBLE) {
                    panel.setVisibility(View.GONE);
                } else {
                    pendingFloorColorHex = selectedFloorColorHex;
                    updateFloorSwatchHighlights();
                    panel.setVisibility(View.VISIBLE);
                    panel.bringToFront();
                }
            });
        }

        if (cancelBtn != null) {
            android.graphics.drawable.GradientDrawable cancelBg = new android.graphics.drawable.GradientDrawable();
            cancelBg.setColor(Color.parseColor("#33FFFFFF"));
            cancelBg.setCornerRadius(40f);
            cancelBtn.setBackground(cancelBg);
            cancelBtn.setOnClickListener(v -> {
                if (panel != null) panel.setVisibility(View.GONE);
            });
        }

        if (okBtn != null) {
            android.graphics.drawable.GradientDrawable okBg = new android.graphics.drawable.GradientDrawable();
            okBg.setColor(Color.WHITE);
            okBg.setCornerRadius(40f);
            okBtn.setBackground(okBg);
            okBtn.setOnClickListener(v -> {
                selectedFloorColorHex = pendingFloorColorHex;
                prefs.edit().putString("floor_light_color", selectedFloorColorHex).apply();
                if (colorBtn != null) {
                    colorBtn.setColorFilter(Color.parseColor(selectedFloorColorHex));
                }
                applyFloorLightColorToWebView(selectedFloorColorHex);
                if (panel != null) panel.setVisibility(View.GONE);
            });
        }

        if (row1 != null && row2 != null) {
            row1.removeAllViews();
            row2.removeAllViews();
            floorSwatchViews.clear();
            String[] colors = new String[] {
                    "#B39598", "#E8EEF5", "#00E5FF", "#2979FF", "#9C27B0",
                    "#FF1744", "#FFAB00", "#00E676", "#FF4081", "#1A1D24"
            };
            float density = getResources().getDisplayMetrics().density;
            int sizePx = Math.round(38 * density);
            int marginPx = Math.round(7 * density);
            for (int i = 0; i < colors.length; i++) {
                final String hex = colors[i];
                View swatch = new View(this);
                swatch.setTag(hex);
                android.widget.LinearLayout.LayoutParams lp = new android.widget.LinearLayout.LayoutParams(sizePx, sizePx);
                lp.setMargins(marginPx, 0, marginPx, 0);
                swatch.setLayoutParams(lp);
                swatch.setClickable(true);
                swatch.setFocusable(true);
                swatch.setOnClickListener(v -> {
                    pendingFloorColorHex = hex;
                    updateFloorSwatchHighlights();
                });
                floorSwatchViews.add(swatch);
                if (i < 5) row1.addView(swatch); else row2.addView(swatch);
            }
            updateFloorSwatchHighlights();
        }

        // Re-apply saved floor light color once the 3D scene finishes loading
        if (homeScreenWebView != null) {
            homeScreenWebView.postDelayed(() -> applyFloorLightColorToWebView(selectedFloorColorHex), 1800);
            homeScreenWebView.postDelayed(() -> applyFloorLightColorToWebView(selectedFloorColorHex), 4000);
        }
    }

    private void updateFloorSwatchHighlights() {
        float density = getResources().getDisplayMetrics().density;
        int selectedStroke = Math.round(3 * density);
        int normalStroke = Math.round(1 * density);
        for (View swatch : floorSwatchViews) {
            String hex = String.valueOf(swatch.getTag());
            boolean isSelected = hex.equalsIgnoreCase(pendingFloorColorHex);
            android.graphics.drawable.GradientDrawable bg = new android.graphics.drawable.GradientDrawable();
            bg.setShape(android.graphics.drawable.GradientDrawable.OVAL);
            bg.setColor(Color.parseColor(hex));
            bg.setStroke(isSelected ? selectedStroke : normalStroke, isSelected ? Color.WHITE : Color.parseColor("#66FFFFFF"));
            swatch.setBackground(bg);
            swatch.setScaleX(isSelected ? 1.15f : 1.0f);
            swatch.setScaleY(isSelected ? 1.15f : 1.0f);
        }
    }

    private void applyFloorLightColorToWebView(String hex) {
        if (homeScreenWebView != null) {
            homeScreenWebView.evaluateJavascript("window.setFloorLightColor?.('" + hex + "')", null);
        }
    }

    private void setGlassDynamicEnabled(boolean enabled) {
'@
    $projText = $projText.Replace('    private void setGlassDynamicEnabled(boolean enabled) {', $pickerJava)
    Write-Utf8File $projPath $projText
} else {
    Write-Host "setupFloorColorPicker already present in ProjectionActivity.java"
}

Write-Host ""
Write-Host "Done! Added bottom-right Liquid Glass Floor Focus Light button + 10-color picker panel with OK/Cancel."

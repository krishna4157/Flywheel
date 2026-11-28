$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res")) {
    Write-Error "Please run this script from the root of your Flywheel repository (where app/src/main/res exists)."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Update activity_projection.xml
#    - Transparent bottom taskbar on launcher screen (no dark solid bar)
#    - Clear LiquidGlassView pills matching the music widget (tint #1A000000)
#    - clipChildren="false" & clipToPadding="false" so jelly press bulge never clips
#    - Transparent button backgrounds (no grey opacity oval on touch)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/activity_projection.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:id="@+id/root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="#000000"
    android:clipChildren="false"
    android:clipToPadding="false">

    <FrameLayout
        android:id="@+id/projection_root"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:background="#000000"
        android:clipChildren="false"
        android:clipToPadding="false">

        <!-- Fullscreen backdrop container so all LiquidGlassViews refract the live 3D VF7 scene -->
        <FrameLayout
            android:id="@+id/homescreen_backdrop"
            android:layout_width="match_parent"
            android:layout_height="match_parent">

            <WebView
                android:id="@+id/homescreen_webview"
                android:layout_width="match_parent"
                android:layout_height="match_parent"
                android:background="#0b0d10" />

        </FrameLayout>

        <!-- Floating Liquid Glass Media Card: ONLY visible on 3D car launcher screen -->
        <include
            android:id="@+id/media_controls"
            layout="@layout/layout_media_controls_dock_widget"
            android:layout_width="390dp"
            android:layout_height="wrap_content"
            android:layout_gravity="bottom|center_horizontal"
            android:layout_marginBottom="86dp"
            android:visibility="visible" />

        <!-- Open app container sits above the 72dp bottom taskbar so apps aren't covered -->
        <FrameLayout
            android:id="@+id/content_frame"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:layout_marginBottom="72dp"
            android:orientation="horizontal" />

        <include
            android:id="@+id/app_drawer"
            layout="@layout/layout_app_drawer"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:layout_marginBottom="72dp"
            android:visibility="gone" />

        <include
            android:id="@+id/notification_drawer"
            layout="@layout/layout_notification_drawer"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:layout_marginBottom="72dp"
            android:visibility="gone" />

        <!-- Transparent Bottom Taskbar over the 3D scene (switches to pure black when an app is open) -->
        <FrameLayout
            android:id="@+id/bottom_taskbar"
            android:layout_width="match_parent"
            android:layout_height="72dp"
            android:layout_gravity="bottom"
            android:paddingHorizontal="18dp"
            android:background="@android:color/transparent"
            android:clipChildren="false"
            android:clipToPadding="false">

            <!-- Left: Clear Liquid Glass Volume Pill [ -  )))  + ] -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/volume_glass_pill"
                android:layout_width="wrap_content"
                android:layout_height="48dp"
                android:layout_gravity="start|center_vertical"
                app:cornerRadius="24dp"
                app:glassMaterial="clear"
                app:refractionHeight="14dp"
                app:bevelWidth="26dp"
                app:refractionFalloff="2.0"
                app:dispersionStrength="0.14"
                app:sensorHighlight="true"
                app:adaptiveTint="false"
                app:glassTint="#1A000000">

                <LinearLayout
                    android:id="@+id/volume_controls"
                    android:layout_width="wrap_content"
                    android:layout_height="match_parent"
                    android:orientation="horizontal"
                    android:gravity="center_vertical"
                    android:paddingHorizontal="8dp"
                    android:clipChildren="false">

                    <ImageButton
                        android:id="@+id/volume_down_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_minus"
                        android:background="@android:color/transparent"
                        android:contentDescription="Volume down" />

                    <ImageButton
                        android:id="@+id/volume_mute_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_up"
                        android:background="@android:color/transparent"
                        android:contentDescription="Toggle mute" />

                    <ImageButton
                        android:id="@+id/volume_up_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_plus"
                        android:background="@android:color/transparent"
                        android:contentDescription="Volume up" />

                </LinearLayout>

            </com.example.liquidglass.LiquidGlassView>

            <!-- Dead Center: Clear Liquid Glass Home + App Launcher + Pinned & Open App Icons -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/dock_glass_pill"
                android:layout_width="wrap_content"
                android:layout_height="54dp"
                android:layout_gravity="center"
                app:cornerRadius="27dp"
                app:glassMaterial="clear"
                app:refractionHeight="14dp"
                app:bevelWidth="26dp"
                app:refractionFalloff="2.0"
                app:dispersionStrength="0.14"
                app:sensorHighlight="true"
                app:adaptiveTint="false"
                app:glassTint="#1A000000">

                <LinearLayout
                    android:layout_width="wrap_content"
                    android:layout_height="match_parent"
                    android:orientation="horizontal"
                    android:gravity="center_vertical"
                    android:paddingHorizontal="12dp"
                    android:clipChildren="false">

                    <ImageButton
                        android:id="@+id/home_button"
                        android:layout_width="44dp"
                        android:layout_height="44dp"
                        android:padding="10dp"
                        android:scaleType="centerInside"
                        android:src="@drawable/ic_home"
                        android:background="@android:color/transparent"
                        android:contentDescription="Home" />

                    <include
                        android:id="@+id/app_dock"
                        layout="@layout/layout_dock"
                        android:layout_width="wrap_content"
                        android:layout_height="wrap_content" />

                </LinearLayout>

            </com.example.liquidglass.LiquidGlassView>

            <!-- Hidden legacy widgets preserved so ProjectionActivity bindings remain null-safe -->
            <LinearLayout
                android:layout_width="0dp"
                android:layout_height="0dp"
                android:visibility="gone"
                android:orientation="horizontal">

                <include
                    android:id="@+id/notification_indicator"
                    layout="@layout/layout_notification_indicator_dock_widget"
                    android:layout_width="1dp"
                    android:layout_height="1dp" />

                <include
                    android:id="@+id/network_indicators"
                    layout="@layout/layout_network_indicators"
                    android:layout_width="1dp"
                    android:layout_height="1dp" />

                <include
                    android:id="@+id/battery_indicator"
                    layout="@layout/layout_battery_indicator"
                    android:layout_width="1dp"
                    android:layout_height="1dp" />

                <ImageButton
                    android:id="@+id/soft_back_button"
                    android:layout_width="1dp"
                    android:layout_height="1dp"
                    android:src="@drawable/soft_back"
                    android:contentDescription="Back" />

            </LinearLayout>

        </FrameLayout>

    </FrameLayout>

    <LinearLayout
        android:id="@+id/popup_notification_overlay"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:orientation="horizontal"
        android:background="@drawable/popup_top_overlay_background"
        android:alpha="0"
        android:visibility="gone">

        <Space
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:layout_weight="1" />

        <FrameLayout
            android:id="@+id/popup_notification_frame"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:layout_weight="1"
            android:layout_marginHorizontal="12dp" />

    </LinearLayout>

    <FrameLayout
        android:id="@+id/popup_incoming_call_overlay"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:paddingBottom="48dp"
        android:background="@drawable/popup_right_overlay_background"
        android:alpha="0"
        android:visibility="gone"
        android:clickable="true">

        <FrameLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_gravity="right|bottom"
            android:padding="12dp"
            tools:ignore="RtlHardcoded">

            <include layout="@layout/layout_incoming_call_popup" />

        </FrameLayout>

    </FrameLayout>

</FrameLayout>
'@

# ==============================================================================
# 2. Update layout_dock.xml (transparent app_drawer_button background, no grey ripple)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/layout_dock.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    android:orientation="horizontal"
    android:gravity="center_vertical"
    android:clipChildren="false">

    <ImageButton
        android:id="@+id/app_drawer_button"
        android:layout_width="44dp"
        android:layout_height="44dp"
        android:padding="10dp"
        android:scaleType="centerInside"
        android:contentDescription="@string/app_drawer_button_content_description"
        android:src="@drawable/ic_app_launcher_grid"
        android:background="@android:color/transparent" />

    <Space
        android:layout_width="4dp"
        android:layout_height="1dp" />

    <HorizontalScrollView
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:fadingEdgeLength="20dp"
        android:requiresFadingEdge="horizontal"
        android:scrollbars="none">

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="horizontal"
            android:gravity="center_vertical">

            <LinearLayout
                android:id="@+id/dock_pinned_items"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:orientation="horizontal"
                android:gravity="center_vertical" />

            <com.google.android.material.divider.MaterialDivider
                android:id="@+id/dock_divider"
                android:layout_width="1dp"
                android:layout_height="24dp"
                android:layout_marginHorizontal="6dp"
                android:background="#40FFFFFF"
                android:focusable="false"
                android:visibility="invisible"
                tools:visibility="visible" />

            <LinearLayout
                android:id="@+id/dock_open_items"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:orientation="horizontal"
                android:gravity="center_vertical" />

        </LinearLayout>

    </HorizontalScrollView>

</LinearLayout>
'@

# ==============================================================================
# 3. Update layout_media_controls_dock_widget.xml
#    - Remove grey oval ripple background from prev/play/next buttons
#    - Pure clear LiquidGlassView tint (#1A000000)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/layout_media_controls_dock_widget.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<com.example.liquidglass.LiquidGlassView xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="390dp"
    android:layout_height="wrap_content"
    app:cornerRadius="24dp"
    app:glassMaterial="clear"
    app:refractionHeight="14dp"
    app:bevelWidth="26dp"
    app:refractionFalloff="2.0"
    app:dispersionStrength="0.14"
    app:sensorHighlight="true"
    app:adaptiveTint="false"
    app:glassTint="#1A000000">

    <!-- Active Media Layout -->
    <LinearLayout
        android:id="@+id/media_active_container"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="vertical"
        android:visibility="gone"
        android:clipChildren="false"
        tools:visibility="visible">

        <LinearLayout
            android:id="@+id/touch_target"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:orientation="horizontal"
            android:gravity="center_vertical"
            android:paddingHorizontal="14dp"
            android:paddingTop="12dp"
            android:paddingBottom="10dp"
            android:clickable="true"
            android:focusable="true">

            <androidx.cardview.widget.CardView
                android:layout_width="48dp"
                android:layout_height="48dp"
                app:cardCornerRadius="12dp"
                app:cardBackgroundColor="#24FFFFFF"
                app:cardElevation="0dp">

                <FrameLayout
                    android:layout_width="match_parent"
                    android:layout_height="match_parent">

                    <ImageView
                        android:id="@+id/media_art_image"
                        android:layout_width="match_parent"
                        android:layout_height="match_parent"
                        android:scaleType="centerCrop"
                        android:src="@drawable/music"
                        android:importantForAccessibility="no" />

                    <ProgressBar
                        android:id="@+id/buffering_indicator"
                        android:layout_width="24dp"
                        android:layout_height="24dp"
                        android:layout_gravity="center"
                        android:visibility="gone" />

                    <ImageView
                        android:id="@+id/playback_error_indicator"
                        android:layout_width="24dp"
                        android:layout_height="24dp"
                        android:layout_gravity="center"
                        android:visibility="gone"
                        android:src="@drawable/small_x"
                        android:importantForAccessibility="no" />

                </FrameLayout>

            </androidx.cardview.widget.CardView>

            <LinearLayout
                android:layout_width="0dp"
                android:layout_height="wrap_content"
                android:layout_weight="1"
                android:layout_marginStart="12dp"
                android:orientation="vertical">

                <TextView
                    android:id="@+id/media_title"
                    android:layout_width="match_parent"
                    android:layout_height="wrap_content"
                    android:textColor="#FFFFFFFF"
                    android:textSize="15sp"
                    android:textStyle="bold"
                    android:maxLines="1"
                    android:ellipsize="end"
                    tools:text="Track Title" />

                <TextView
                    android:id="@+id/media_subtitle"
                    android:layout_width="match_parent"
                    android:layout_height="wrap_content"
                    android:layout_marginTop="2dp"
                    android:textColor="#CCFFFFFF"
                    android:textSize="12sp"
                    android:maxLines="1"
                    android:ellipsize="end"
                    tools:text="Artist Name" />

            </LinearLayout>

        </LinearLayout>

        <View
            android:layout_width="match_parent"
            android:layout_height="1dp"
            android:layout_marginHorizontal="14dp"
            android:background="#2EFFFFFF" />

        <LinearLayout
            android:layout_width="match_parent"
            android:layout_height="48dp"
            android:orientation="horizontal"
            android:gravity="center"
            android:paddingHorizontal="16dp"
            android:clipChildren="false">

            <ImageButton
                android:id="@+id/skip_prev_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/skip_previous"
                android:background="@android:color/transparent"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

            <ImageButton
                android:id="@+id/play_pause_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/play_arrow"
                android:background="@android:color/transparent"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

            <ImageButton
                android:id="@+id/skip_next_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/skip_next"
                android:background="@android:color/transparent"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

        </LinearLayout>

    </LinearLayout>

    <!-- Empty / Idle State Layout (always visible on launcher screen; opens selected music app on click) -->
    <LinearLayout
        android:id="@+id/media_empty_container"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:gravity="center"
        android:paddingHorizontal="20dp"
        android:paddingVertical="22dp"
        android:clickable="true"
        android:focusable="true"
        android:visibility="visible">

        <ImageView
            android:layout_width="28dp"
            android:layout_height="28dp"
            android:src="@drawable/music"
            app:tint="#FFFFFFFF"
            android:importantForAccessibility="no" />

        <TextView
            android:id="@+id/media_empty_label"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginStart="12dp"
            android:text="Tap to open music"
            android:textColor="#E6FFFFFF"
            android:textSize="14sp"
            android:textStyle="bold" />

    </LinearLayout>

</com.example.liquidglass.LiquidGlassView>
'@

# ==============================================================================
# 4. Wire Liquid Touch Jelly Animation & Transparent-to-Black Taskbar in ProjectionActivity.java
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

if ($projText -notmatch 'import android\.view\.MotionEvent;') {
    $projText = $projText -replace '(import android\.os\.Build;)', "`$1`nimport android.view.MotionEvent;`nimport android.view.ViewGroup;`nimport android.view.animation.OvershootInterpolator;`nimport android.widget.ImageButton;"
}

$newMethods = @'
    private void setupLiquidGlassAndHomeButton() {
        View backdrop = findViewById(R.id.homescreen_backdrop);
        int[] glassIds = new int[] {
                R.id.media_controls,
                R.id.volume_glass_pill,
                R.id.dock_glass_pill
        };
        for (int id : glassIds) {
            View v = findViewById(id);
            if (v instanceof LiquidGlassView glass) {
                if (backdrop != null) glass.setBackdropSource(backdrop);
                glass.setEnableDynamicBackground(true);
                glass.setEnablePressEffect(true);
                glass.setPressScale(1.06f);
                glass.setElasticity(0.32f);
                glass.setCollectFrameStats(false);
                glass.setClipChildren(false);
                glass.setClipToPadding(false);
                forwardTouchesToGlass(glass, glass);
            }
        }

        View homeBtn = findViewById(R.id.home_button);
        if (homeBtn != null) {
            homeBtn.setOnClickListener(v -> goToLauncherHome());
        }
    }

    private void forwardTouchesToGlass(View view, LiquidGlassView glass) {
        if (view != glass && (view.isClickable() || view instanceof ImageButton)) {
            view.setOnTouchListener((v, event) -> {
                int[] glassLoc = new int[2];
                int[] viewLoc = new int[2];
                glass.getLocationInWindow(glassLoc);
                v.getLocationInWindow(viewLoc);

                MotionEvent copy = MotionEvent.obtain(event);
                copy.offsetLocation(viewLoc[0] - glassLoc[0], viewLoc[1] - glassLoc[1]);
                glass.onTouchEvent(copy);
                copy.recycle();

                if (v instanceof ImageButton) {
                    int action = event.getActionMasked();
                    if (action == MotionEvent.ACTION_DOWN) {
                        v.animate().scaleX(1.2f).scaleY(1.2f).setDuration(100).start();
                    } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        v.animate().scaleX(1.0f).scaleY(1.0f).setDuration(260)
                                .setInterpolator(new OvershootInterpolator(2.4f)).start();
                    }
                }
                return false;
            });
        }
        if (view instanceof ViewGroup group) {
            for (int i = 0; i < group.getChildCount(); i++) {
                forwardTouchesToGlass(group.getChildAt(i), glass);
            }
        }
    }

    private void goToLauncherHome() {
        if (notificationDisplay != null) notificationDisplay.closeNotificationDrawer();
        if (appDrawer != null) appDrawer.close();
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.GONE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.TRANSPARENT);
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);
    }

    private void showAppContentAndHideMediaCard() {
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.VISIBLE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.parseColor("#EB000000"));
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);
    }
'@

# Replace previous setupLiquidGlassAndHomeButton..showAppContentAndHideMediaCard block cleanly
$pattern = '(?s)    private void setupLiquidGlassAndHomeButton\(\).*?    private void showAppContentAndHideMediaCard\(\)\s*\{.*?\}'
if ($projText -match $pattern) {
    $projText = [System.Text.RegularExpressions.Regex]::Replace($projText, $pattern, $newMethods)
    Write-Utf8File $projPath $projText
} else {
    Write-Warning "Could not locate existing setupLiquidGlassAndHomeButton block in ProjectionActivity.java - please ensure apply_liquid_glass_v2.ps1 was run first."
}

Write-Host ""
Write-Host "Done! Water-drop liquid jelly touch animation, transparent bottom glass bar, and clean button press spring applied."

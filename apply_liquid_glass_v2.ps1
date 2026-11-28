$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res")) {
    Write-Error "Please run this script from the root of your Flywheel repository (where app/src/main/res exists)."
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
# 1. Add QWEA0/Liquid-Glass-Android (JitPack) to Gradle files
# ==============================================================================

$settingsKts = "settings.gradle.kts"
if (Test-Path $settingsKts) {
    $settingsText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $settingsKts))
    if ($settingsText -notmatch 'jitpack\.io') {
        $settingsText = $settingsText -replace '(mavenCentral\(\))', "`$1`n        maven { url = uri(""https://jitpack.io"") }"
        Write-Utf8File $settingsKts $settingsText
    } else {
        Write-Host "JitPack already present in $settingsKts"
    }
}

$appGradleKts = "app/build.gradle.kts"
if (Test-Path $appGradleKts) {
    $gradleText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $appGradleKts))
    if ($gradleText -notmatch 'com\.github\.QWEA0:liquidglass') {
        $gradleText = $gradleText -replace '(dependencies\s*\{)', "`$1`n    implementation(""com.github.QWEA0:liquidglass:v2.0.11"")"
        Write-Utf8File $appGradleKts $gradleText
    } else {
        Write-Host "QWEA0:liquidglass already present in $appGradleKts"
    }
}

# ==============================================================================
# 2. Vector Icons (-, +, Home, Volume, App Launcher Grid) & Clean Drawables
# ==============================================================================

Write-Utf8File "app/src/main/res/drawable/ic_home.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M10,20v-6h4v6h5v-8h3L12,3 2,12h3v8z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/ic_volume_minus.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M5,11h14v2H5z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/ic_volume_plus.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/ic_volume_up.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M3,9v6h4l5,5V4L7,9H3zM16.5,12c0,-1.77 -1.02,-3.29 -2.5,-4.03v8.05c1.48,-0.73 2.5,-2.25 2.5,-4.02zM14,3.23v2.06c2.89,0.86 5,3.54 5,6.71s-2.11,5.85 -5,6.71v2.06c4.01,-0.91 7,-4.49 7,-8.77s-2.99,-7.86 -7,-8.77z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/ic_app_launcher_grid.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M4,8h4V4H4v4zM10,20h4v-4h-4v4zM4,20h4v-4H4v4zM4,14h4v-4H4v4zM10,14h4v-4h-4v4zM16,4v4h4V4h-4zM10,8h4V4h-4v4zM16,14h4v-4h-4v4zM16,20h4v-4h-4v4z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/glass_media_button_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<ripple xmlns:android="http://schemas.android.com/apk/res/android"
    android:color="#40FFFFFF">
    <item android:id="@android:id/mask">
        <shape android:shape="oval">
            <solid android:color="#FFFFFFFF" />
        </shape>
    </item>
</ripple>
'@

Write-Utf8File "app/src/main/res/drawable/dock_item_inactive_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#1AFFFFFF" />
    <corners android:radius="12dp" />
</shape>
'@

Write-Utf8File "app/src/main/res/drawable/dock_item_active_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#42FFFFFF" />
    <corners android:radius="12dp" />
    <stroke
        android:width="1.2dp"
        android:color="#99FFFFFF" />
</shape>
'@

# ==============================================================================
# 3. Layouts using QWEA0/Liquid-Glass-Android (LiquidGlassView)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/activity_projection.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:id="@+id/root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="#000000">

    <FrameLayout
        android:id="@+id/projection_root"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:background="#000000"
        android:clipChildren="false">

        <!-- Fullscreen backdrop container so LiquidGlassView refracts the live 3D VF7 scene -->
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
            android:layout_marginBottom="88dp"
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

        <!-- Pure Black Bottom Taskbar with real QWEA0 LiquidGlassView pills -->
        <FrameLayout
            android:id="@+id/bottom_taskbar"
            android:layout_width="match_parent"
            android:layout_height="72dp"
            android:layout_gravity="bottom"
            android:paddingHorizontal="18dp"
            android:background="#B3000000"
            android:clipChildren="false">

            <!-- Left: Liquid Glass Volume Pill [ -  )))  + ] -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/volume_glass_pill"
                android:layout_width="wrap_content"
                android:layout_height="48dp"
                android:layout_gravity="start|center_vertical"
                app:cornerRadius="24dp"
                app:glassMaterial="clear"
                app:refractionHeight="10dp"
                app:bevelWidth="20dp"
                app:dispersionStrength="0.12"
                app:sensorHighlight="true"
                app:adaptiveTint="false"
                app:glassTint="#59000000">

                <LinearLayout
                    android:id="@+id/volume_controls"
                    android:layout_width="wrap_content"
                    android:layout_height="match_parent"
                    android:orientation="horizontal"
                    android:gravity="center_vertical"
                    android:paddingHorizontal="6dp">

                    <ImageButton
                        android:id="@+id/volume_down_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_minus"
                        android:background="@drawable/glass_media_button_background"
                        android:contentDescription="Volume down" />

                    <ImageButton
                        android:id="@+id/volume_mute_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_up"
                        android:background="@drawable/glass_media_button_background"
                        android:contentDescription="Toggle mute" />

                    <ImageButton
                        android:id="@+id/volume_up_button"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:src="@drawable/ic_volume_plus"
                        android:background="@drawable/glass_media_button_background"
                        android:contentDescription="Volume up" />

                </LinearLayout>

            </com.example.liquidglass.LiquidGlassView>

            <!-- Dead Center: Liquid Glass Home + App Launcher + Pinned & Open App Icons -->
            <com.example.liquidglass.LiquidGlassView
                android:id="@+id/dock_glass_pill"
                android:layout_width="wrap_content"
                android:layout_height="54dp"
                android:layout_gravity="center"
                app:cornerRadius="27dp"
                app:glassMaterial="clear"
                app:refractionHeight="12dp"
                app:bevelWidth="22dp"
                app:dispersionStrength="0.12"
                app:sensorHighlight="true"
                app:adaptiveTint="false"
                app:glassTint="#59000000">

                <LinearLayout
                    android:layout_width="wrap_content"
                    android:layout_height="match_parent"
                    android:orientation="horizontal"
                    android:gravity="center_vertical"
                    android:paddingHorizontal="10dp">

                    <!-- Home Button: minimizes all open tabs back to 3D car + music launcher -->
                    <ImageButton
                        android:id="@+id/home_button"
                        android:layout_width="44dp"
                        android:layout_height="44dp"
                        android:padding="10dp"
                        android:scaleType="centerInside"
                        android:src="@drawable/ic_home"
                        android:background="@drawable/glass_media_button_background"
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

Write-Utf8File "app/src/main/res/layout/layout_dock.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    android:orientation="horizontal"
    android:gravity="center_vertical">

    <ImageButton
        android:id="@+id/app_drawer_button"
        android:layout_width="44dp"
        android:layout_height="44dp"
        android:padding="10dp"
        android:scaleType="centerInside"
        android:contentDescription="@string/app_drawer_button_content_description"
        android:src="@drawable/ic_app_launcher_grid"
        android:background="@drawable/glass_media_button_background" />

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

Write-Utf8File "app/src/main/res/layout/layout_dock_icon.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="44dp"
    android:layout_height="44dp">

    <androidx.cardview.widget.CardView
        android:layout_width="34dp"
        android:layout_height="34dp"
        android:layout_gravity="center"
        app:cardBackgroundColor="@android:color/transparent"
        app:cardCornerRadius="10dp"
        app:cardElevation="0dp">

        <ImageView
            android:id="@+id/app_icon"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:importantForAccessibility="no"
            android:scaleType="centerCrop"
            tools:src="@mipmap/ic_launcher" />

    </androidx.cardview.widget.CardView>

</FrameLayout>
'@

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
    app:glassTint="#59000000">

    <!-- Active Media Layout -->
    <LinearLayout
        android:id="@+id/media_active_container"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="vertical"
        android:visibility="gone"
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
            android:paddingHorizontal="16dp">

            <ImageButton
                android:id="@+id/skip_prev_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/skip_previous"
                android:background="@drawable/glass_media_button_background"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

            <ImageButton
                android:id="@+id/play_pause_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/play_arrow"
                android:background="@drawable/glass_media_button_background"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

            <ImageButton
                android:id="@+id/skip_next_button"
                android:layout_width="0dp"
                android:layout_height="40dp"
                android:layout_weight="1"
                android:src="@drawable/skip_next"
                android:background="@drawable/glass_media_button_background"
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
# 4. Restore Open App Icons in AppDock.java + Restore Content Visibility on Tap
# ==============================================================================

$appDockPath = "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/AppDock.java"
$appDockText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $appDockPath))

# Restore divider/openItems visibility if hidden by previous script
$appDockText = $appDockText.Replace(
    'dividerView.setVisibility(View.GONE); openItemsView.setVisibility(View.GONE);',
    'dividerView.setVisibility(openItemsView.getChildCount() > 0 ? View.VISIBLE : View.INVISIBLE);'
)

# When tapping any dock app icon (including already-active minimized app), restore content_frame and hide launcher media card
if ($appDockText -notmatch 'R\.id\.content_frame') {
    $appDockText = $appDockText.Replace(
        'touchTarget.setOnClickListener(v -> {',
        'touchTarget.setOnClickListener(v -> { View rootWin = rootView.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); View mc = rootWin.findViewById(R.id.media_controls); if (mc != null) mc.setVisibility(View.GONE);'
    )
}
Write-Utf8File $appDockPath $appDockText

# ==============================================================================
# 5. Update MediaControlsWidget.java (respects launcher-only visibility)
# ==============================================================================

$mcwPath = "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
$mcwText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mcwPath))
if ($mcwText -notmatch 'private boolean launcherVisible = true;') {
    $mcwText = $mcwText.Replace(
        'private final Deque<SessionWrapper> orderedMediaSessions = new LinkedList<>();',
        "private final Deque<SessionWrapper> orderedMediaSessions = new LinkedList<>();`n    private boolean launcherVisible = true;`n    private boolean enabledInSettings = true;"
    )
    $mcwText = $mcwText.Replace(
        "if (!settingsManager.isShowMediaControlsEnabled()) {`n            hide();`n            return;`n        }",
        "enabledInSettings = settingsManager.isShowMediaControlsEnabled();`n        if (!enabledInSettings) {`n            hide();`n            return;`n        }"
    )
    $mcwText = $mcwText.Replace(
        "private void show() {`n        root.setVisibility(View.VISIBLE);`n    }",
        "public void setLauncherVisible(boolean visible) {`n        this.launcherVisible = visible;`n        if (!enabledInSettings) {`n            root.setVisibility(View.GONE);`n            return;`n        }`n        root.setVisibility(visible ? View.VISIBLE : View.GONE);`n    }`n`n    private void show() {`n        if (enabledInSettings && launcherVisible) root.setVisibility(View.VISIBLE);`n    }"
    )
    # When tapping music card to open music app, also un-minimize content_frame & hide launcher music card
    $mcwText = $mcwText.Replace(
        'taskManager.dynamicOpen(app.get());',
        'View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); taskManager.dynamicOpen(app.get());'
    )
    $mcwText = $mcwText.Replace(
        'taskManager.dynamicOpen(savedApp);',
        'View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); taskManager.dynamicOpen(savedApp);'
    )
    $mcwText = $mcwText.Replace(
        'taskManager.dynamicOpen(app);',
        'View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); taskManager.dynamicOpen(app);'
    )
    Write-Utf8File $mcwPath $mcwText
}

# ==============================================================================
# 6. Wire QWEA0 LiquidGlassView, Home Minimize Button, & Launcher-Only Media Card in ProjectionActivity.java
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

if ($projText -notmatch 'import com\.example\.liquidglass\.LiquidGlassView;') {
    $projText = $projText -replace '(import android\.os\.Build;)', "`$1`nimport com.example.liquidglass.LiquidGlassView;"
}
if ($projText -notmatch 'import android\.media\.AudioManager;') {
    $projText = $projText -replace '(import android\.os\.Build;)', "`$1`nimport android.media.AudioManager;"
}

# Configure LiquidGlassView dynamic backdrop & Home button inside onCreate
if ($projText -notmatch 'setupLiquidGlassAndHomeButton') {
    $projText = $projText.Replace(
        '        taskManager.registerListener(this);',
        "        taskManager.registerListener(this);`n        setupLiquidGlassAndHomeButton();"
    )

    $helperMethods = @'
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
                glass.setCollectFrameStats(false);
            }
        }

        View homeBtn = findViewById(R.id.home_button);
        if (homeBtn != null) {
            homeBtn.setOnClickListener(v -> goToLauncherHome());
        }
    }

    private void goToLauncherHome() {
        if (notificationDisplay != null) notificationDisplay.closeNotificationDrawer();
        if (appDrawer != null) appDrawer.close();
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.GONE);
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);
    }

    private void showAppContentAndHideMediaCard() {
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.VISIBLE);
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);
    }

'@

    # Insert helper methods right before setupHomeScreenWebView
    $projText = $projText.Replace(
        '    @SuppressLint("SetJavaScriptEnabled")',
        $helperMethods + '    @SuppressLint("SetJavaScriptEnabled")'
    )

    # Also ensure launching/switching to a task shows content_frame and hides media card
    $projText = $projText -replace '(public void onSwitchTask\([^\)]*\)\s*\{)', "`$1`n        if (newTask != null) { showAppContentAndHideMediaCard(); } else { goToLauncherHome(); }"
    Write-Utf8File $projPath $projText
} else {
    Write-Host "LiquidGlassView and Home button already wired in ProjectionActivity.java"
}

Write-Host ""
Write-Host "Done! Real QWEA0 Liquid-Glass-Android UI, open app dock icons, Home button, launcher-only media card, and -/+ volume controls applied."
Write-Host "Now run Gradle Sync + Clean Rebuild in Android Studio (or .\gradlew clean assembleDebug)."

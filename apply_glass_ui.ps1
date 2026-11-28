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
# 1. Pure Black macOS 26 Liquid Glass Drawables & Vector Icons
# ==============================================================================

Write-Utf8File "app/src/main/res/drawable/glass_taskbar_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item>
        <shape android:shape="rectangle">
            <solid android:color="#EB000000" />
        </shape>
    </item>
    <item android:height="1dp" android:gravity="top">
        <shape android:shape="rectangle">
            <solid android:color="#2EFFFFFF" />
        </shape>
    </item>
</layer-list>
'@

Write-Utf8File "app/src/main/res/drawable/glass_media_card_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item>
        <shape android:shape="rectangle">
            <gradient
                android:angle="270"
                android:startColor="#B812141A"
                android:centerColor="#C807080B"
                android:endColor="#D9000000" />
            <corners android:radius="22dp" />
            <stroke
                android:width="1dp"
                android:color="#3BFFFFFF" />
        </shape>
    </item>
    <item android:top="1dp" android:left="1dp" android:right="1dp" android:bottom="44dp">
        <shape android:shape="rectangle">
            <gradient
                android:angle="270"
                android:startColor="#1EFFFFFF"
                android:endColor="#00FFFFFF" />
            <corners
                android:topLeftRadius="21dp"
                android:topRightRadius="21dp"
                android:bottomLeftRadius="0dp"
                android:bottomRightRadius="0dp" />
        </shape>
    </item>
</layer-list>
'@

Write-Utf8File "app/src/main/res/drawable/glass_dock_button_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<ripple xmlns:android="http://schemas.android.com/apk/res/android"
    android:color="#40FFFFFF">
    <item>
        <shape android:shape="rectangle">
            <gradient
                android:angle="270"
                android:startColor="#30FFFFFF"
                android:centerColor="#14FFFFFF"
                android:endColor="#99000000" />
            <corners android:radius="14dp" />
            <stroke
                android:width="1dp"
                android:color="#3DFFFFFF" />
        </shape>
    </item>
</ripple>
'@

Write-Utf8File "app/src/main/res/drawable/glass_media_button_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<ripple xmlns:android="http://schemas.android.com/apk/res/android"
    android:color="#38FFFFFF">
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
    <gradient
        android:angle="270"
        android:startColor="#26FFFFFF"
        android:centerColor="#10FFFFFF"
        android:endColor="#8C000000" />
    <corners android:radius="14dp" />
    <stroke
        android:width="1dp"
        android:color="#33FFFFFF" />
</shape>
'@

Write-Utf8File "app/src/main/res/drawable/dock_item_active_background.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="270"
        android:startColor="#4DFFFFFF"
        android:centerColor="#28FFFFFF"
        android:endColor="#80000000" />
    <corners android:radius="14dp" />
    <stroke
        android:width="1.5dp"
        android:color="#80FFFFFF" />
</shape>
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

Write-Utf8File "app/src/main/res/drawable/ic_chevron_left.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#CCFFFFFF"
        android:pathData="M15.41,7.41L14,6l-6,6 6,6 1.41,-1.41L10.83,12z" />
</vector>
'@

Write-Utf8File "app/src/main/res/drawable/ic_chevron_right.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#CCFFFFFF"
        android:pathData="M10,6L8.59,7.41 13.17,12l-4.58,4.59L10,18l6,-6z" />
</vector>
'@

# ==============================================================================
# 2. Updated Layouts (Pure Black Bottom Bar + Centered Glass Launcher + Media Card)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/activity_projection.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools"
    android:id="@+id/root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="#000000">

    <LinearLayout
        android:id="@+id/projection_root"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:orientation="vertical"
        android:background="#000000">

        <FrameLayout
            android:layout_width="match_parent"
            android:layout_height="0dp"
            android:layout_weight="1">

            <WebView
                android:id="@+id/homescreen_webview"
                android:layout_width="match_parent"
                android:layout_height="match_parent"
                android:background="#0b0d10" />

            <!-- Floating macOS 26 Liquid Glass Media Card centered above the taskbar -->
            <include
                android:id="@+id/media_controls"
                layout="@layout/layout_media_controls_dock_widget"
                android:layout_width="380dp"
                android:layout_height="wrap_content"
                android:layout_gravity="bottom|center_horizontal"
                android:layout_marginBottom="16dp"
                android:visibility="visible" />

            <FrameLayout
                android:id="@+id/content_frame"
                android:layout_width="match_parent"
                android:layout_height="match_parent"
                android:orientation="horizontal" />

            <include
                android:id="@+id/app_drawer"
                layout="@layout/layout_app_drawer"
                android:layout_width="match_parent"
                android:layout_height="match_parent"
                android:visibility="gone" />

            <include
                android:id="@+id/notification_drawer"
                layout="@layout/layout_notification_drawer"
                android:layout_width="match_parent"
                android:layout_height="match_parent"
                android:visibility="gone" />

        </FrameLayout>

        <!-- Pure black Liquid Glass bottom taskbar (no Material You tint) -->
        <FrameLayout
            android:id="@+id/bottom_taskbar"
            android:layout_width="match_parent"
            android:layout_height="68dp"
            android:paddingHorizontal="18dp"
            android:background="@drawable/glass_taskbar_background">

            <!-- Left: Volume rocker < ())) > -->
            <LinearLayout
                android:id="@+id/volume_controls"
                android:layout_width="wrap_content"
                android:layout_height="44dp"
                android:layout_gravity="start|center_vertical"
                android:orientation="horizontal"
                android:gravity="center_vertical"
                android:paddingHorizontal="6dp"
                android:background="@drawable/glass_dock_button_background">

                <ImageButton
                    android:id="@+id/volume_down_button"
                    android:layout_width="36dp"
                    android:layout_height="36dp"
                    android:src="@drawable/ic_chevron_left"
                    android:background="@drawable/glass_media_button_background"
                    android:contentDescription="Volume down" />

                <ImageButton
                    android:id="@+id/volume_mute_button"
                    android:layout_width="36dp"
                    android:layout_height="36dp"
                    android:src="@drawable/ic_volume_up"
                    android:background="@drawable/glass_media_button_background"
                    android:contentDescription="Toggle mute" />

                <ImageButton
                    android:id="@+id/volume_up_button"
                    android:layout_width="36dp"
                    android:layout_height="36dp"
                    android:src="@drawable/ic_chevron_right"
                    android:background="@drawable/glass_media_button_background"
                    android:contentDescription="Volume up" />

            </LinearLayout>

            <!-- Dead Center: macOS 26 Liquid Glass App Launcher & Pinned Apps -->
            <include
                android:id="@+id/app_dock"
                layout="@layout/layout_dock"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_gravity="center" />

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

    </LinearLayout>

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

    <!-- macOS 26 Liquid Glass Start / App Launcher button -->
    <ImageButton
        android:id="@+id/app_drawer_button"
        android:layout_width="46dp"
        android:layout_height="46dp"
        android:padding="10dp"
        android:scaleType="centerInside"
        android:contentDescription="@string/app_drawer_button_content_description"
        android:src="@drawable/ic_app_launcher_grid"
        android:background="@drawable/glass_dock_button_background" />

    <Space
        android:layout_width="8dp"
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

            <!-- Recent / open items hidden per design -->
            <com.google.android.material.divider.MaterialDivider
                android:id="@+id/dock_divider"
                android:layout_width="1dp"
                android:layout_height="24dp"
                android:layout_marginHorizontal="6dp"
                android:focusable="false"
                android:visibility="gone" />

            <LinearLayout
                android:id="@+id/dock_open_items"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:orientation="horizontal"
                android:visibility="gone" />

        </LinearLayout>

    </HorizontalScrollView>

</LinearLayout>
'@

Write-Utf8File "app/src/main/res/layout/layout_dock_icon.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="46dp"
    android:layout_height="46dp">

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
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="380dp"
    android:layout_height="wrap_content"
    android:background="@drawable/glass_media_card_background"
    android:elevation="12dp">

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
                app:cardBackgroundColor="#1FFFFFFF"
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
                    android:textColor="#B3FFFFFF"
                    android:textSize="12sp"
                    android:maxLines="1"
                    android:ellipsize="end"
                    tools:text="Artist Name" />

            </LinearLayout>

        </LinearLayout>

        <!-- Subtle glass hairline divider -->
        <View
            android:layout_width="match_parent"
            android:layout_height="1dp"
            android:layout_marginHorizontal="14dp"
            android:background="#24FFFFFF" />

        <!-- Playback Controls Row -->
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

    <!-- Empty / Idle State Layout (always visible when nothing is playing; opens selected music app on click) -->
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

        <FrameLayout
            android:layout_width="44dp"
            android:layout_height="44dp"
            android:background="@drawable/glass_dock_button_background">

            <ImageView
                android:layout_width="24dp"
                android:layout_height="24dp"
                android:layout_gravity="center"
                android:src="@drawable/music"
                app:tint="#FFFFFFFF"
                android:importantForAccessibility="no" />

        </FrameLayout>

        <TextView
            android:id="@+id/media_empty_label"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginStart="14dp"
            android:text="Tap to open music"
            android:textColor="#D9FFFFFF"
            android:textSize="14sp"
            android:textStyle="bold" />

    </LinearLayout>

</FrameLayout>
'@

# ==============================================================================
# 3. Java Updates: MediaControlsWidget.java, AppDock.java, ProjectionActivity.java
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java" @'
package io.benwiegand.projection.geargrinder.projection.ui;

import static android.media.session.PlaybackState.*;
import static android.media.session.PlaybackState.STATE_SKIPPING_TO_QUEUE_ITEM;
import static android.media.session.PlaybackState.STATE_STOPPED;

import static io.benwiegand.projection.geargrinder.util.UiUtil.dpToPx;

import android.content.ComponentName;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSession;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.util.Deque;
import java.util.LinkedList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.function.Supplier;

import io.benwiegand.projection.geargrinder.NotificationService;
import io.benwiegand.projection.geargrinder.PackageService;
import io.benwiegand.projection.geargrinder.R;
import io.benwiegand.projection.geargrinder.pm.AppRecord;
import io.benwiegand.projection.geargrinder.projection.ui.task.ProjectionTaskManager;
import io.benwiegand.projection.geargrinder.settings.SettingsManager;
import io.benwiegand.projection.geargrinder.thread.ResourceLoaderThread;

public class MediaControlsWidget {
    private static final String TAG = MediaControlsWidget.class.getSimpleName();

    private static final boolean LOG_DEBUG = false;
    private static final String PREFS_NAME = "flywheel_media_prefs";
    private static final String KEY_SELECTED_MUSIC_PKG = "selected_music_package";

    private static final String[] FALLBACK_MUSIC_PACKAGES = new String[] {
            "com.google.android.apps.youtube.music",
            "com.spotify.music",
            "com.apple.android.music",
            "com.amazon.mp3",
            "com.jio.media.jiobeats",
            "com.gaana",
            "com.bsbportal.music"
    };

    private final Context context;
    private final View root;
    private final Handler handler;

    private final ProjectionTaskManager taskManager;
    private final Supplier<Optional<PackageService.ServiceBinder>> getPackageBinder;
    private final SharedPreferences mediaPrefs;

    private final ResourceLoaderThread artLoaderThread;
    private Object artLoadToken = new Object();

    private final ComponentName notificationListenerComponent;
    private final MediaSessionManager mediaSessionManager;

    private final Deque<SessionWrapper> orderedMediaSessions = new LinkedList<>();

    public MediaControlsWidget(View root, Handler handler, ProjectionTaskManager taskManager, Supplier<Optional<PackageService.ServiceBinder>> getPackageBinder, SettingsManager settingsManager) {
        context = root.getContext();
        this.root = root;
        this.handler = handler;
        this.taskManager = taskManager;
        this.getPackageBinder = getPackageBinder;
        this.mediaPrefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);

        artLoaderThread = new ResourceLoaderThread(handler, -1);

        notificationListenerComponent = new ComponentName(context, NotificationService.class);
        mediaSessionManager = context.getSystemService(MediaSessionManager.class);

        if (!settingsManager.isShowMediaControlsEnabled()) {
            hide();
            return;
        }

        View touchTarget = root.findViewById(R.id.touch_target);
        if (touchTarget != null) touchTarget.setOnClickListener(v -> openNowPlayingApp());

        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (emptyContainer != null) emptyContainer.setOnClickListener(v -> openSelectedMusicApp());

        root.findViewById(R.id.skip_prev_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.skipPrev();
        });
        root.findViewById(R.id.play_pause_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.playPause();
        });
        root.findViewById(R.id.skip_next_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.skipNext();
        });

        try {
            mediaSessionManager.addOnActiveSessionsChangedListener(this::onActiveMediaSessionsChanged, notificationListenerComponent, handler);
            onActiveMediaSessionsChanged(mediaSessionManager.getActiveSessions(notificationListenerComponent));
        } catch (SecurityException e) {
            Log.w(TAG, "missing permission for media controls: " + e);
            showEmptyState();
        }
    }

    public void destroy() {
        mediaSessionManager.removeOnActiveSessionsChangedListener(this::onActiveMediaSessionsChanged);
        for (SessionWrapper session : orderedMediaSessions)
            session.destroy();
    }

    private void hide() {
        root.setVisibility(View.GONE);
    }

    private void show() {
        root.setVisibility(View.VISIBLE);
    }

    private void showEmptyState() {
        show();
        View activeContainer = root.findViewById(R.id.media_active_container);
        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (activeContainer != null) activeContainer.setVisibility(View.GONE);
        if (emptyContainer != null) emptyContainer.setVisibility(View.VISIBLE);
    }

    private void showActiveState() {
        show();
        View activeContainer = root.findViewById(R.id.media_active_container);
        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (emptyContainer != null) emptyContainer.setVisibility(View.GONE);
        if (activeContainer != null) activeContainer.setVisibility(View.VISIBLE);
    }

    private void updatePlaybackState(SessionWrapper session) {
        ImageButton skipPrevButton = root.findViewById(R.id.skip_prev_button);
        ImageButton playPauseButton = root.findViewById(R.id.play_pause_button);
        ImageButton skipNextButton = root.findViewById(R.id.skip_next_button);
        View bufferingIndicator = root.findViewById(R.id.buffering_indicator);
        View errorIndicator = root.findViewById(R.id.playback_error_indicator);

        playPauseButton.setImageResource(session.isPlaying() ? R.drawable.pause : R.drawable.play_arrow);
        bufferingIndicator.setVisibility(session.isLoading() ? View.VISIBLE : View.GONE);
        errorIndicator.setVisibility(session.isError() ? View.VISIBLE : View.GONE);

        PlaybackState playbackState = session.getPlaybackState();
        long actions = playbackState != null ? playbackState.getActions() : 0;
        skipPrevButton.setVisibility((actions & ACTION_SKIP_TO_PREVIOUS) != 0 ? View.VISIBLE : View.INVISIBLE);
        skipNextButton.setVisibility((actions & ACTION_SKIP_TO_NEXT) != 0 ? View.VISIBLE : View.INVISIBLE);
    }

    private void updateMetadata(SessionWrapper session) {
        MediaMetadata metadata = session != null ? session.getMetadata() : null;
        ImageView artImageView = root.findViewById(R.id.media_art_image);
        TextView titleView = root.findViewById(R.id.media_title);
        TextView subtitleView = root.findViewById(R.id.media_subtitle);

        artImageView.setImageResource(R.drawable.music);

        if (titleView != null) {
            String title = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_TITLE) : null;
            titleView.setText(title != null && !title.isEmpty() ? title : "Now Playing");
        }
        if (subtitleView != null) {
            String artist = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_ARTIST) : null;
            if (artist == null || artist.isEmpty()) {
                artist = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_ALBUM) : null;
            }
            if (artist == null || artist.isEmpty()) {
                artist = session != null ? session.getController().getPackageName() : "";
            }
            subtitleView.setText(artist);
        }

        if (metadata == null) return;

        Object token = new Object();
        artLoadToken = token;
        artLoaderThread.execute(() -> {
            Bitmap bitmap = metadata.getBitmap(MediaMetadata.METADATA_KEY_ART);
            if (bitmap == null) bitmap = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
            if (bitmap == null) return null;
            int imageSize = (int) dpToPx(context, 48);
            return Bitmap.createScaledBitmap(bitmap, imageSize, imageSize, true);
        }, bitmap -> {
            if (bitmap == null) return;
            if (artLoadToken != token) return;
            artImageView.setImageBitmap(bitmap);
        });
    }

    private void updateNowPlaying() {
        SessionWrapper activeSession = getActiveSession();
        if (activeSession == null) {
            updateMetadata(null);
            showEmptyState();
            return;
        }
        String pkg = activeSession.getController().getPackageName();
        if (pkg != null && !pkg.isEmpty()) {
            mediaPrefs.edit().putString(KEY_SELECTED_MUSIC_PKG, pkg).apply();
        }
        updatePlaybackState(activeSession);
        updateMetadata(activeSession);
        showActiveState();
    }

    private void onActiveMediaSessionsChanged(@Nullable List<MediaController> mediaControllers) {
        Log.d(TAG, "media sessions update: " + mediaControllers);
        if (mediaControllers == null) {
            try {
                mediaControllers = mediaSessionManager.getActiveSessions(notificationListenerComponent);
                Log.d(TAG, "session list: " + mediaControllers);
            } catch (SecurityException e) {
                Log.e(TAG, "missing permission to get media sessions: " + e);
                mediaControllers = List.of();
            }
        }

        if (LOG_DEBUG) {
            for (MediaController controller : mediaControllers) {
                Log.d(TAG, " - " + controller.getPackageName());
                Log.d(TAG, " --- " + controller.getPlaybackState());
            }
        }

        List<SessionWrapper> oldSessions = List.copyOf(orderedMediaSessions);
        orderedMediaSessions.clear();

        for (MediaController controller : mediaControllers) {
            MediaSession.Token token = controller.getSessionToken();
            SessionWrapper session = null;
            for (SessionWrapper oldSession : oldSessions) {
                if (!token.equals(oldSession.getToken())) continue;
                session = oldSession;
                break;
            }

            if (session == null) session = new SessionWrapper(controller);
            orderedMediaSessions.add(session);
        }

        updateNowPlaying();
    }

    private void promoteSessionToActive(SessionWrapper session) {
        Log.v(TAG, "promoting session to active: " + session);
        orderedMediaSessions.remove(session);
        orderedMediaSessions.addFirst(session);
        updateNowPlaying();
    }

    private SessionWrapper getActiveSession() {
        return orderedMediaSessions.peekFirst();
    }

    private MediaController getActiveMediaController() {
        SessionWrapper session = getActiveSession();
        if (session == null) return null;
        return session.getController();
    }

    private Optional<AppRecord> getActiveMediaApp() {
        MediaController activeSession = getActiveMediaController();
        if (activeSession == null) return Optional.empty();
        return getPackageBinder.get()
                .map(b -> b.getApp(activeSession.getPackageName()));
    }

    private void openNowPlayingApp() {
        Optional<AppRecord> app = getActiveMediaApp();
        if (app.isPresent()) {
            taskManager.dynamicOpen(app.get());
        } else {
            openSelectedMusicApp();
        }
    }

    private void openSelectedMusicApp() {
        Optional<PackageService.ServiceBinder> binderOpt = getPackageBinder.get();
        if (binderOpt.isEmpty()) return;
        PackageService.ServiceBinder binder = binderOpt.get();

        String savedPkg = mediaPrefs.getString(KEY_SELECTED_MUSIC_PKG, null);
        if (savedPkg != null) {
            AppRecord savedApp = binder.getApp(savedPkg);
            if (savedApp != null) {
                taskManager.dynamicOpen(savedApp);
                return;
            }
        }

        for (String pkg : FALLBACK_MUSIC_PACKAGES) {
            AppRecord app = binder.getApp(pkg);
            if (app != null) {
                mediaPrefs.edit().putString(KEY_SELECTED_MUSIC_PKG, pkg).apply();
                taskManager.dynamicOpen(app);
                return;
            }
        }
    }

    private class SessionWrapper extends MediaController.Callback {
        private final MediaController controller;
        private int state = STATE_NONE;

        public SessionWrapper(MediaController controller) {
            this.controller = controller;
            PlaybackState playbackState = controller.getPlaybackState();
            if (playbackState != null) state = playbackState.getState();

            controller.registerCallback(this, handler);
        }

        public void destroy() {
            controller.unregisterCallback(this);
        }

        public boolean isPlaying() {
            return switch (state) {
                case STATE_PLAYING,
                     STATE_FAST_FORWARDING,
                     STATE_REWINDING,
                     STATE_BUFFERING,
                     STATE_CONNECTING,
                     STATE_SKIPPING_TO_PREVIOUS,
                     STATE_SKIPPING_TO_QUEUE_ITEM,
                     STATE_SKIPPING_TO_NEXT -> true;
                case STATE_PAUSED,
                     STATE_STOPPED,
                     STATE_NONE,
                     STATE_ERROR -> false;
                default -> {
                    Log.wtf(TAG, "unhandled playback state: " + state, new AssertionError());
                    yield false;
                }
            };
        }

        public boolean isLoading() {
            return switch (state) {
                case STATE_BUFFERING,
                     STATE_CONNECTING,
                     STATE_SKIPPING_TO_PREVIOUS,
                     STATE_SKIPPING_TO_QUEUE_ITEM,
                     STATE_SKIPPING_TO_NEXT -> true;
                default -> false;
            };
        }

        public boolean isError() {
            return state == STATE_ERROR;
        }

        public MediaController getController() {
            return controller;
        }

        public PlaybackState getPlaybackState() {
            return controller.getPlaybackState();
        }

        public MediaMetadata getMetadata() {
            return controller.getMetadata();
        }

        public MediaSession.Token getToken() {
            return controller.getSessionToken();
        }

        private void sendKeyPress(MediaController mediaController, int keyCode) {
            if (!mediaController.dispatchMediaButtonEvent(new KeyEvent(KeyEvent.ACTION_DOWN, keyCode)))
                Log.e(TAG, "media key down failed");

            if (!mediaController.dispatchMediaButtonEvent(new KeyEvent(KeyEvent.ACTION_UP, keyCode)))
                Log.e(TAG, "media key up failed");
        }

        public void skipPrev() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for skip prev");
                controller.getTransportControls().skipToPrevious();
                return;
            }

            Log.i(TAG, "using media button for skip prev");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_PREVIOUS);
        }

        public void playPause() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for play/pause");
                if (isPlaying()) {
                    controller.getTransportControls().pause();
                } else {
                    controller.getTransportControls().play();
                }
                return;
            }

            Log.i(TAG, "using media button for play/pause");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE);
        }

        public void skipNext() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for skip next");
                controller.getTransportControls().skipToNext();
                return;
            }

            Log.i(TAG, "using media button for skip next");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_NEXT);
        }

        @Override
        public void onMetadataChanged(@Nullable MediaMetadata metadata) {
            if (getActiveSession() == this)
                updateMetadata(this);
        }

        @Override
        public void onPlaybackStateChanged(@Nullable PlaybackState playbackState) {
            SessionWrapper activeSession = getActiveSession();
            boolean wasPlaying = isPlaying();
            state = playbackState != null ? playbackState.getState() : STATE_NONE;
            boolean playingTransition = isPlaying() && !wasPlaying;
            boolean playingInactive = isPlaying() && activeSession != null && !activeSession.isPlaying();
            if (activeSession != this && (playingInactive || playingTransition)) {
                if (playingInactive) Log.d(TAG, "non-active session is playing while active session isn't");
                if (playingTransition) Log.d(TAG, "non-active session just started playing");
                promoteSessionToActive(this);
                return;
            }

            if (getActiveSession() == this)
                updatePlaybackState(this);
        }

        @Override
        public boolean equals(Object o) {
            if (!(o instanceof SessionWrapper that)) return false;
            return Objects.equals(controller.getSessionToken(), that.controller.getSessionToken());
        }

        @Override
        public int hashCode() {
            return Objects.hashCode(controller.getSessionToken().hashCode());
        }

        @NonNull
        @Override
        public String toString() {
            return controller.getPackageName() + ": " + getPlaybackState();
        }
    }

}
'@

# Patch AppDock.java to keep openItemsView / dividerView hidden (no [Rec] recent slot)
$appDockPath = "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/AppDock.java"
$appDockText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $appDockPath))
$appDockText = $appDockText -replace 'dividerView\.setVisibility\(openItemsView\.getChildCount\(\) > 0 \? View\.VISIBLE : View\.INVISIBLE\);', 'dividerView.setVisibility(View.GONE); openItemsView.setVisibility(View.GONE);'
Write-Utf8File $appDockPath $appDockText

# Patch ProjectionActivity.java to wire the < ())) > volume buttons
$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))
if ($projText -notmatch 'import android\.media\.AudioManager;') {
    $projText = $projText -replace '(import android\.os\.Build;)', "`$1`nimport android.media.AudioManager;"
}
if ($projText -notmatch 'volume_down_button') {
    $volSnippet = @'
        findViewById(R.id.soft_back_button).setOnClickListener(v -> getOnBackPressedDispatcher().onBackPressed());

        AudioManager volumeAudioManager = getSystemService(AudioManager.class);
        View volDown = findViewById(R.id.volume_down_button);
        if (volDown != null && volumeAudioManager != null) {
            volDown.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI));
        }
        View volMute = findViewById(R.id.volume_mute_button);
        if (volMute != null && volumeAudioManager != null) {
            volMute.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI));
        }
        View volUp = findViewById(R.id.volume_up_button);
        if (volUp != null && volumeAudioManager != null) {
            volUp.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI));
        }
'@
    $projText = $projText.Replace(
        '        findViewById(R.id.soft_back_button).setOnClickListener(v -> getOnBackPressedDispatcher().onBackPressed());',
        $volSnippet
    )
    Write-Utf8File $projPath $projText
} else {
    Write-Host "Volume buttons already wired in ProjectionActivity.java"
}

Write-Host ""
Write-Host "All macOS 26 Liquid Glass UI files applied! Rebuild your APK to see the new bottom panel."

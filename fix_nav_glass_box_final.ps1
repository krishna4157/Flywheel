$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res/layout/layout_nav_hud_overlay.xml")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# 1. Clean layout_nav_hud_overlay.xml (no empty LiquidGlassView that measures 0x0 over SurfaceView apps)
Write-Utf8File "app/src/main/res/layout/layout_nav_hud_overlay.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    android:maxWidth="360dp">

    <LinearLayout
        android:id="@+id/nav_hud_content_row"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:gravity="center_vertical"
        android:paddingHorizontal="16dp"
        android:paddingVertical="12dp">

        <ImageView
            android:id="@+id/nav_hud_arrow"
            android:layout_width="48dp"
            android:layout_height="70dp"
            android:layout_marginEnd="14dp"
            android:scaleType="fitCenter"
            android:src="@drawable/ic_hud_turn_left"
            android:visibility="gone"
            android:importantForAccessibility="no"
            tools:visibility="visible" />

        <LinearLayout
            android:id="@+id/nav_hud_text_column"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="vertical">

            <TextView
                android:id="@+id/nav_hud_distance"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:textColor="#FFFFFFFF"
                android:textSize="22sp"
                android:textStyle="bold"
                android:maxLines="1"
                android:visibility="gone"
                tools:text="80 m"
                tools:visibility="visible" />

            <TextView
                android:id="@+id/nav_hud_instruction"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:textColor="#EBFFFFFF"
                android:textSize="14sp"
                android:textStyle="bold"
                android:maxLines="2"
                android:ellipsize="end"
                tools:text="Turn left" />

            <TextView
                android:id="@+id/nav_hud_subtext"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:textColor="#A6FFFFFF"
                android:textSize="12sp"
                android:maxLines="1"
                android:ellipsize="end"
                android:visibility="gone"
                tools:text="Arrive 1:09 am"
                tools:visibility="visible" />

        </LinearLayout>

    </LinearLayout>

</FrameLayout>
'@

# 2. Update ProjectionActivity.java:
#    - Remove R.id.nav_hud_glass_bg from glassIds
#    - Set translucent black glass pill background on nav_hud_content_row when over apps,
#      and null background (plain text) when on the 3D launcher
$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

# Remove R.id.nav_hud_glass_bg from glassIds array cleanly
$projText = [regex]::Replace($projText, '\s*R\.id\.nav_hud_glass_bg,?\r?\n', "`n")

# Replace the nav_hud_glass_bg sizing block with direct background toggle on nav_hud_content_row
$newToggle = @'
        View contentRow = card.findViewById(R.id.nav_hud_content_row);
        if (contentRow != null) {
            if (isHomescreenFocused) {
                contentRow.setBackground(null);
            } else {
                float d = getResources().getDisplayMetrics().density;
                android.graphics.drawable.GradientDrawable glassPill = new android.graphics.drawable.GradientDrawable();
                glassPill.setColor(Color.parseColor("#CC0A0C10"));
                glassPill.setCornerRadius(22f * d);
                glassPill.setStroke(Math.max(1, Math.round(1.2f * d)), Color.parseColor("#55FFFFFF"));
                contentRow.setBackground(glassPill);
            }
        }
        android.widget.LinearLayout textCol = card.findViewById(R.id.nav_hud_text_column);
'@

$projText = [regex]::Replace(
    $projText,
    '(?s)        View glassBg = card\.findViewById\(R\.id\.nav_hud_glass_bg\);.*?        android\.widget\.LinearLayout textCol = card\.findViewById\(R\.id\.nav_hud_text_column\);',
    $newToggle
)

Write-Utf8File $projPath $projText
Write-Host "Done! Plain text on 3D launcher + crisp dark glass pill card over all other apps."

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

# ==============================================================================
# 1. Split layout_nav_hud_overlay.xml into a FrameLayout with toggleable
#    LiquidGlassView background (hidden on launcher, visible over other apps)
# ==============================================================================

Write-Utf8File "app/src/main/res/layout/layout_nav_hud_overlay.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    xmlns:tools="http://schemas.android.com/tools"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    android:maxWidth="360dp">

    <!-- Frosted Liquid Glass backdrop: hidden on 3D launcher, shown over other apps -->
    <com.example.liquidglass.LiquidGlassView
        android:id="@+id/nav_hud_glass_bg"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        app:cornerRadius="22dp"
        app:glassMaterial="clear"
        app:refractionHeight="12dp"
        app:bevelWidth="24dp"
        app:refractionFalloff="2.0"
        app:dispersionStrength="0.14"
        app:sensorHighlight="false"
        app:adaptiveTint="false"
        app:glassTint="#33000000" />

    <LinearLayout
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

# ==============================================================================
# 2. Update ProjectionActivity.java:
#    - Wire R.id.nav_hud_glass_bg for LiquidGlass backdrop
#    - Hide nav_hud_glass_bg (plain text only) when isHomescreenFocused == true
#    - Show nav_hud_glass_bg (full glass card) when another app is open
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

# Point LiquidGlass backdrop setup to nav_hud_glass_bg instead of nav_hud_card
$projText = $projText.Replace('R.id.nav_hud_card,', 'R.id.nav_hud_glass_bg,')
$projText = $projText.Replace(
    "R.id.nav_hud_card`r`n",
    "R.id.nav_hud_glass_bg`r`n"
)
$projText = $projText.Replace(
    "R.id.nav_hud_card`n",
    "R.id.nav_hud_glass_bg`n"
)

# Toggle nav_hud_glass_bg visibility & right-align text cleanly on homescreen
if ($projText -notmatch 'nav_hud_glass_bg') {
    Write-Warning "Note: R.id.nav_hud_card was not in glassIds; adding glass toggle directly in updateTopRightNavHud."
}

if ($projText -notmatch 'View glassBg = card\.findViewById\(R\.id\.nav_hud_glass_bg\);') {
    $toggleCode = @'
        View glassBg = card.findViewById(R.id.nav_hud_glass_bg);
        if (glassBg != null) {
            glassBg.setVisibility(isHomescreenFocused ? View.GONE : View.VISIBLE);
        }
        android.widget.LinearLayout textCol = card.findViewById(R.id.nav_hud_text_column);
        if (textCol != null) {
            textCol.setGravity(isHomescreenFocused ? android.view.Gravity.END : android.view.Gravity.START);
        }

        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);
'@
    $projText = $projText.Replace(
        '        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);',
        $toggleCode
    )
}

Write-Utf8File $projPath $projText
Write-Host ""
Write-Host "Done! Directions now show as clean plain text on the 3D launcher and inside a Liquid Glass card over other apps."

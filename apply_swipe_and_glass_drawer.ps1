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
# 1. Add skipNextFromSwipe() / skipPrevFromSwipe() to MediaControlsWidget.java
# ==============================================================================

$mcwPath = "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
$mcwText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mcwPath))

if ($mcwText -notmatch 'skipNextFromSwipe') {
    $swipeMethods = @'
    public void skipNextFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipNext();
    }

    public void skipPrevFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipPrev();
    }

'@
    $mcwText = $mcwText.Replace(
        '    public void destroy() {',
        $swipeMethods + '    public void destroy() {'
    )
    Write-Utf8File $mcwPath $mcwText
} else {
    Write-Host "Swipe methods already present in MediaControlsWidget.java"
}

# ==============================================================================
# 2. Wire Left->Right (Next) and Right->Left (Previous) swipe on Media Card
#    + wire app_drawer_glass to LiquidGlassView backdrop in ProjectionActivity.java
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

# Add R.id.app_drawer_glass into glassIds if not already present
if ($projText -notmatch 'R\.id\.app_drawer_glass') {
    $projText = $projText.Replace(
        '                R.id.dock_glass_pill',
        "                R.id.dock_glass_pill,`n                R.id.app_drawer_glass"
    )
}

# Replace forwardTouchesToGlass to include horizontal swipe detection on media_controls
$swipeForwardMethod = @'
    private void forwardTouchesToGlass(View view, LiquidGlassView glass) {
        boolean isMediaCard = glass.getId() == R.id.media_controls;
        if (isMediaCard && view == glass) {
            final float[] downPos = new float[2];
            final float swipeThreshold = 48f * getResources().getDisplayMetrics().density;
            glass.setOnTouchListener((v, event) -> {
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    downPos[0] = event.getRawX();
                    downPos[1] = event.getRawY();
                } else if (action == MotionEvent.ACTION_UP) {
                    float dx = event.getRawX() - downPos[0];
                    float dy = event.getRawY() - downPos[1];
                    if (Math.abs(dx) > swipeThreshold && Math.abs(dx) > Math.abs(dy) * 1.3f && mediaControlsWidget != null) {
                        if (dx > 0) {
                            mediaControlsWidget.skipNextFromSwipe();
                        } else {
                            mediaControlsWidget.skipPrevFromSwipe();
                        }
                        return true;
                    }
                }
                return false;
            });
        }
        if (view != glass && (view.isClickable() || view instanceof ImageButton)) {
            final float[] downPos = new float[2];
            final float swipeThreshold = 48f * getResources().getDisplayMetrics().density;
            view.setOnTouchListener((v, event) -> {
                int[] glassLoc = new int[2];
                int[] viewLoc = new int[2];
                glass.getLocationInWindow(glassLoc);
                v.getLocationInWindow(viewLoc);

                MotionEvent copy = MotionEvent.obtain(event);
                copy.offsetLocation(viewLoc[0] - glassLoc[0], viewLoc[1] - glassLoc[1]);
                glass.onTouchEvent(copy);
                copy.recycle();

                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    downPos[0] = event.getRawX();
                    downPos[1] = event.getRawY();
                    if (v instanceof ImageButton) {
                        v.animate().scaleX(1.2f).scaleY(1.2f).setDuration(100).start();
                    }
                } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    if (v instanceof ImageButton) {
                        v.animate().scaleX(1.0f).scaleY(1.0f).setDuration(260)
                                .setInterpolator(new OvershootInterpolator(2.4f)).start();
                    }
                    if (isMediaCard && action == MotionEvent.ACTION_UP && mediaControlsWidget != null) {
                        float dx = event.getRawX() - downPos[0];
                        float dy = event.getRawY() - downPos[1];
                        if (Math.abs(dx) > swipeThreshold && Math.abs(dx) > Math.abs(dy) * 1.3f) {
                            if (dx > 0) {
                                mediaControlsWidget.skipNextFromSwipe();
                            } else {
                                mediaControlsWidget.skipPrevFromSwipe();
                            }
                            return true; // consume swipe so it doesn't also trigger tap-to-open-app
                        }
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
'@

$fwdPattern = '(?s)    private void forwardTouchesToGlass\(View view, LiquidGlassView glass\)\s*\{.*?\n    \}'
if ($projText -match $fwdPattern) {
    $projText = [System.Text.RegularExpressions.Regex]::Replace($projText, $fwdPattern, $swipeForwardMethod)
    Write-Utf8File $projPath $projText
} else {
    Write-Warning "Could not locate forwardTouchesToGlass in ProjectionActivity.java - please run apply_liquid_glass_jelly.ps1 first."
}

# ==============================================================================
# 3. Convert App List / App Drawer (layout_app_drawer.xml) to Pure Liquid Glass
#    - Removes purple / Material You surface background
#    - Wraps drawer content inside LiquidGlassView (@+id/app_drawer_glass)
#    - Preserves EVERY existing view ID inside layout_app_drawer.xml
# ==============================================================================

$drawerPath = "app/src/main/res/layout/layout_app_drawer.xml"
$drawerFullPath = Join-Path (Get-Location) $drawerPath
$drawerRaw = [System.IO.File]::ReadAllText($drawerFullPath)

if ($drawerRaw -notmatch 'app_drawer_glass') {
    [xml]$doc = $drawerRaw
    $androidNs = "http://schemas.android.com/apk/res/android"
    $appNs = "http://schemas.android.com/apk/res-auto"

    $oldRoot = $doc.DocumentElement

    # Strip any Material / purple background from the existing root and immediate children
    if ($oldRoot.HasAttribute("background", $androidNs)) {
        $oldRoot.SetAttribute("background", $androidNs, "@android:color/transparent")
    }
    if ($oldRoot.HasAttribute("backgroundTint", $androidNs)) {
        $oldRoot.RemoveAttribute("backgroundTint", $androidNs)
    }
    foreach ($child in $oldRoot.ChildNodes) {
        if ($child -is [System.Xml.XmlElement]) {
            if ($child.HasAttribute("background", $androidNs)) {
                $bg = $child.GetAttribute("background", $androidNs)
                if ($bg -match 'colorSurface|colorBackground|colorDock|colorPrimary|colorSecondary|cardBackground') {
                    $child.SetAttribute("background", $androidNs, "@android:color/transparent")
                }
            }
            if ($child.HasAttribute("backgroundTint", $androidNs)) {
                $child.RemoveAttribute("backgroundTint", $androidNs)
            }
        }
    }

    # Ensure root has xmlns:app
    if (-not $oldRoot.HasAttribute("xmlns:app")) {
        $oldRoot.SetAttribute("xmlns:app", $appNs)
    }

    # Create new outer FrameLayout + LiquidGlassView container
    $newDoc = New-Object System.Xml.XmlDocument
    $decl = $newDoc.CreateXmlDeclaration("1.0", "utf-8", $null)
    $newDoc.AppendChild($decl) | Out-Null

    $outer = $newDoc.CreateElement("FrameLayout")
    $outer.SetAttribute("xmlns:android", $androidNs)
    $outer.SetAttribute("xmlns:app", $appNs)
    $outer.SetAttribute("layout_width", $androidNs, "match_parent")
    $outer.SetAttribute("layout_height", $androidNs, "match_parent")
    $outer.SetAttribute("padding", $androidNs, "18dp")
    $outer.SetAttribute("background", $androidNs, "#33000000")
    $outer.SetAttribute("clickable", $androidNs, "true")
    $outer.SetAttribute("focusable", $androidNs, "true")
    $outer.SetAttribute("clipChildren", $androidNs, "false")
    $outer.SetAttribute("clipToPadding", $androidNs, "false")

    $glass = $newDoc.CreateElement("com.example.liquidglass.LiquidGlassView")
    $glass.SetAttribute("id", $androidNs, "@+id/app_drawer_glass")
    $glass.SetAttribute("layout_width", $androidNs, "match_parent")
    $glass.SetAttribute("layout_height", $androidNs, "match_parent")
    $glass.SetAttribute("cornerRadius", $appNs, "28dp")
    $glass.SetAttribute("glassMaterial", $appNs, "clear")
    $glass.SetAttribute("refractionHeight", $appNs, "14dp")
    $glass.SetAttribute("bevelWidth", $appNs, "26dp")
    $glass.SetAttribute("refractionFalloff", $appNs, "2.0")
    $glass.SetAttribute("dispersionStrength", $appNs, "0.14")
    $glass.SetAttribute("sensorHighlight", $appNs, "true")
    $glass.SetAttribute("adaptiveTint", $appNs, "false")
    $glass.SetAttribute("glassTint", $appNs, "#59000000")

    $importedOldRoot = $newDoc.ImportNode($oldRoot, $true)
    $importedOldRoot.SetAttribute("layout_width", $androidNs, "match_parent")
    $importedOldRoot.SetAttribute("layout_height", $androidNs, "match_parent")
    $importedOldRoot.SetAttribute("background", $androidNs, "@android:color/transparent")

    $glass.AppendChild($importedOldRoot) | Out-Null
    $outer.AppendChild($glass) | Out-Null
    $newDoc.AppendChild($outer) | Out-Null

    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Indent = $true
    $settings.IndentChars = "    "
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $writer = [System.Xml.XmlWriter]::Create($drawerFullPath, $settings)
    $newDoc.Save($writer)
    $writer.Close()
    Write-Host "Updated: $drawerPath (wrapped in LiquidGlassView, removed Material purple background)"
} else {
    Write-Host "app_drawer_glass already present in $drawerPath"
}

# Ensure app drawer icon labels are crisp white on dark glass (no Material tint)
$drawerIconPath = "app/src/main/res/layout/layout_app_drawer_icon.xml"
if (Test-Path $drawerIconPath) {
    $iconText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $drawerIconPath))
    $iconText = $iconText -replace 'android:textColor="[^"]+"', 'android:textColor="#FFFFFFFF"'
    Write-Utf8File $drawerIconPath $iconText
}

Write-Host ""
Write-Host "Done! Music card swipe (L->R Next, R->L Previous) and Liquid Glass App Drawer applied. Rebuild and reinstall the APK."

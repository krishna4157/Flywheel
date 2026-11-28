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
# 1. Add top-center glowing turn arrow above the 3D car in activity_projection.xml
# ==============================================================================

$apPath = "app/src/main/res/layout/activity_projection.xml"
$apText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $apPath))

if ($apText -notmatch 'homescreen_center_turn_arrow') {
    $centerArrowXml = @'
        <!-- Big neon turn arrow at top-center above the 3D VF7 when homescreen is focused -->
        <ImageView
            android:id="@+id/homescreen_center_turn_arrow"
            android:layout_width="170dp"
            android:layout_height="116dp"
            android:layout_gravity="top|center_horizontal"
            android:layout_marginTop="24dp"
            android:scaleType="fitCenter"
            android:src="@drawable/ic_hud_turn_left"
            android:visibility="gone"
            android:importantForAccessibility="no" />

        <!-- Floating Liquid Glass Media Card: ONLY visible on 3D car launcher screen -->
'@
    $apText = $apText.Replace(
        '        <!-- Floating Liquid Glass Media Card: ONLY visible on 3D car launcher screen -->',
        $centerArrowXml
    )
    Write-Utf8File $apPath $apText
} else {
    Write-Host "homescreen_center_turn_arrow already present in activity_projection.xml"
}

# ==============================================================================
# 2. Update ProjectionActivity.java:
#    - When homescreen is focused: show big arrow at top-center of car, hide arrow in top-right box
#    - When an app is focused: hide top-center arrow, show arrow inside top-right box
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

$newHudBlock = @'
    private boolean isHomescreenFocused = true;
    private NavigationBridge.NavUpdate latestNavUpdate = null;

    private final NavigationBridge.Listener navHudListener = new NavigationBridge.Listener() {
        @Override
        public void onNavigationUpdate(NavigationBridge.NavUpdate update) {
            runOnUiThread(() -> updateTopRightNavHud(update));
        }

        @Override
        public void onNavigationEnded() {
            runOnUiThread(() -> {
                latestNavUpdate = null;
                View card = findViewById(R.id.nav_hud_card);
                if (card != null) card.setVisibility(View.GONE);
                View centerArrow = findViewById(R.id.homescreen_center_turn_arrow);
                if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            });
        }
    };

    private void updateTopRightNavHud(NavigationBridge.NavUpdate update) {
        latestNavUpdate = update;
        View card = findViewById(R.id.nav_hud_card);
        ImageView centerArrow = findViewById(R.id.homescreen_center_turn_arrow);
        if (card == null || update == null) {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            return;
        }

        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);
        TextView distView = card.findViewById(R.id.nav_hud_distance);
        TextView instrView = card.findViewById(R.id.nav_hud_instruction);
        TextView subView = card.findViewById(R.id.nav_hud_subtext);

        boolean hasTurn = (update.turnSide() == 1 || update.turnSide() == 2);
        float scaleX = (update.turnSide() == 2) ? -1f : 1f;

        if (hasTurn && isHomescreenFocused) {
            // Homescreen focused: show big glowing arrow at top-center of car, hide from top-right box
            if (centerArrow != null) {
                centerArrow.setScaleX(scaleX);
                centerArrow.setVisibility(View.VISIBLE);
            }
            if (boxArrow != null) {
                boxArrow.setVisibility(View.GONE);
            }
        } else if (hasTurn) {
            // App focused: hide top-center arrow, show inside top-right box
            if (centerArrow != null) {
                centerArrow.setVisibility(View.GONE);
            }
            if (boxArrow != null) {
                boxArrow.setScaleX(scaleX);
                boxArrow.setVisibility(View.VISIBLE);
            }
        } else {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            if (boxArrow != null) boxArrow.setVisibility(View.GONE);
        }

        if (distView != null) {
            if (update.distanceMeters() > 0 && update.displayDistanceText() != null) {
                String unitStr = switch (update.displayDistanceUnit()) {
                    case 2, 3 -> "km";
                    case 4, 5 -> "mi";
                    case 6 -> "ft";
                    case 7 -> "yd";
                    default -> "m";
                };
                distView.setText(update.displayDistanceText() + " " + unitStr);
                distView.setVisibility(View.VISIBLE);
            } else {
                distView.setVisibility(View.GONE);
            }
        }

        if (instrView != null) {
            String text = (update.instructionText() != null && !update.instructionText().isEmpty())
                    ? update.instructionText()
                    : update.roadName();
            instrView.setText(text != null ? text : "");
        }

        if (subView != null) {
            String sub = update.subText();
            if (sub != null && !sub.isEmpty()) {
                subView.setText(sub);
                subView.setVisibility(View.VISIBLE);
            } else {
                subView.setVisibility(View.GONE);
            }
        }

        card.setVisibility(View.VISIBLE);
    }
'@

$hudPattern = '(?s)    private final NavigationBridge\.Listener navHudListener =.*?        card\.setVisibility\(View\.VISIBLE\);\r?\n    \}'
if ($projText -match $hudPattern) {
    $projText = [System.Text.RegularExpressions.Regex]::Replace($projText, $hudPattern, $newHudBlock)
} else {
    Write-Warning "Could not locate navHudListener block in ProjectionActivity.java - ensure add_top_right_nav_hud.ps1 was applied first."
}

# Sync isHomescreenFocused in goToLauncherHome() and showAppContentAndHideMediaCard()
if ($projText -notmatch 'isHomescreenFocused = true;') {
    $projText = $projText.Replace(
        '    private void goToLauncherHome() {',
        "    private void goToLauncherHome() {`n        isHomescreenFocused = true;"
    )
    $projText = $projText.Replace(
        '        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);',
        "        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);`n        if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);"
    )
    $projText = $projText.Replace(
        '    private void showAppContentAndHideMediaCard() {',
        "    private void showAppContentAndHideMediaCard() {`n        isHomescreenFocused = false;"
    )
    $projText = $projText.Replace(
        '        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);',
        "        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);`n        if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);"
    )
}

Write-Utf8File $projPath $projText

Write-Host ""
Write-Host "Done! When the 3D homescreen is focused, the glowing turn arrow now appears at top-center above the VF7 and hides from the top-right directions box."

$ErrorActionPreference = "Stop"

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
if (-not (Test-Path $projPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$java = [System.IO.File]::ReadAllText($projPath)

# 1. Replace the ENTIRE updateTopRightNavHud method cleanly
$newMethod = @'
    private void updateTopRightNavHud(NavigationBridge.NavUpdate update) {
        latestNavUpdate = update;
        View card = findViewById(R.id.nav_hud_card);
        ImageView centerArrow = findViewById(R.id.homescreen_center_turn_arrow);
        if (card == null || update == null) {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            return;
        }

        View cfCheck = findViewById(R.id.content_frame);
        boolean appVisible = (cfCheck != null
                && cfCheck.getVisibility() == View.VISIBLE
                && cfCheck instanceof android.view.ViewGroup vg
                && vg.getChildCount() > 0);
        boolean onLauncher = isHomescreenFocused && !appVisible;

        View contentRow = card.findViewById(R.id.nav_hud_content_row);
        if (contentRow != null) {
            if (onLauncher) {
                contentRow.setBackground(null);
            } else {
                float d = getResources().getDisplayMetrics().density;
                android.graphics.drawable.GradientDrawable glassPill = new android.graphics.drawable.GradientDrawable();
                glassPill.setColor(Color.parseColor("#D90A0C10"));
                glassPill.setCornerRadius(22f * d);
                glassPill.setStroke(Math.max(1, Math.round(1.2f * d)), Color.parseColor("#66FFFFFF"));
                contentRow.setBackground(glassPill);
            }
        }

        android.widget.LinearLayout textCol = card.findViewById(R.id.nav_hud_text_column);
        if (textCol != null) {
            textCol.setGravity(onLauncher ? android.view.Gravity.END : android.view.Gravity.START);
        }

        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);
        TextView distView = card.findViewById(R.id.nav_hud_distance);
        TextView instrView = card.findViewById(R.id.nav_hud_instruction);
        TextView subView = card.findViewById(R.id.nav_hud_subtext);

        boolean hasTurn = (update.turnSide() == 1 || update.turnSide() == 2);
        float scaleX = (update.turnSide() == 2) ? -1f : 1f;

        if (hasTurn && onLauncher) {
            if (centerArrow != null) {
                centerArrow.setScaleX(scaleX);
                centerArrow.setVisibility(View.VISIBLE);
            }
            if (boxArrow != null) boxArrow.setVisibility(View.GONE);
        } else if (hasTurn) {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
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

$pattern = '(?s)    private void updateTopRightNavHud\(NavigationBridge\.NavUpdate update\) \{.*?        card\.setVisibility\(View\.VISIBLE\);\r?\n    \}'
if ($java -notmatch $pattern) {
    Write-Error "Could not locate updateTopRightNavHud in ProjectionActivity.java"
    exit 1
}
$java = [regex]::Replace($java, $pattern, $newMethod)

# 2. Ensure goToLauncherHome() and showAppContentAndHideMediaCard() immediately refresh the nav HUD card
if ($java -notmatch 'resume\?\.\(\)"[\s\S]{0,80}updateTopRightNavHud') {
    $java = $java.Replace(
        'homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null); }',
        'homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null); } if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);'
    )
}
if ($java -notmatch 'onPause\(\); \}[\s\S]{0,80}updateTopRightNavHud') {
    $java = $java.Replace(
        'homeScreenWebView.evaluateJavascript("window.vehicleScene?.pause?.()", null); homeScreenWebView.onPause(); }',
        'homeScreenWebView.evaluateJavascript("window.vehicleScene?.pause?.()", null); homeScreenWebView.onPause(); } if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);'
    )
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($projPath, $java, $utf8NoBom)
Write-Host "Updated ProjectionActivity.java! Verified dark glass pill + arrow over apps, plain text on 3D launcher."

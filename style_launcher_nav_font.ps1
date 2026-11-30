$ErrorActionPreference = "Stop"

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
if (-not (Test-Path $projPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$java = [System.IO.File]::ReadAllText($projPath)

$oldLine = '        TextView subView = card.findViewById(R.id.nav_hud_subtext);'
$newBlock = @'
        TextView subView = card.findViewById(R.id.nav_hud_subtext);

        // Match top-left "VF 7 Sky" sleek big typography on the 3D launcher; keep compact over apps
        if (distView != null) {
            distView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, onLauncher ? 36f : 22f);
            distView.setTypeface(android.graphics.Typeface.create(
                    onLauncher ? "sans-serif-light" : "sans-serif",
                    onLauncher ? android.graphics.Typeface.NORMAL : android.graphics.Typeface.BOLD
            ));
            distView.setLetterSpacing(onLauncher ? -0.02f : 0f);
        }
        if (instrView != null) {
            instrView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, onLauncher ? 16f : 14f);
            instrView.setTypeface(android.graphics.Typeface.create(
                    onLauncher ? "sans-serif-light" : "sans-serif",
                    onLauncher ? android.graphics.Typeface.NORMAL : android.graphics.Typeface.BOLD
            ));
        }
        if (subView != null) {
            subView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 12f);
            subView.setTextColor(Color.parseColor(onLauncher ? "#99FFFFFF" : "#B3FFFFFF"));
        }
'@

if ($java -notmatch 'COMPLEX_UNIT_SP, onLauncher \? 36f') {
    if (-not $java.Contains($oldLine)) {
        Write-Error "Could not locate nav_hud_subtext lookup in ProjectionActivity.java"
        exit 1
    }
    $java = $java.Replace($oldLine, $newBlock)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($projPath, $java, $utf8NoBom)
    Write-Host "Updated ProjectionActivity.java! Launcher distance is now 36sp sleek light sans-serif matching 'VF 7 Sky'."
} else {
    Write-Host "Launcher nav typography already applied."
}

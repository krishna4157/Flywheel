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

# 1. Add android:id="@+id/nav_hud_content_row" to the inner LinearLayout in layout_nav_hud_overlay.xml
$xmlPath = "app/src/main/res/layout/layout_nav_hud_overlay.xml"
$xml = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $xmlPath))
if ($xml -notmatch 'nav_hud_content_row') {
    $xml = $xml.Replace(
        '    <LinearLayout',
        "    <LinearLayout`n        android:id=`"@+id/nav_hud_content_row`""
    )
    Write-Utf8File $xmlPath $xml
}

# 2. Sync nav_hud_glass_bg exact width & height from nav_hud_content_row whenever another app is open
$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

$oldBlock = @'
        View glassBg = card.findViewById(R.id.nav_hud_glass_bg);
        if (glassBg != null) {
            glassBg.setVisibility(isHomescreenFocused ? View.GONE : View.VISIBLE);
        }
'@

$newBlock = @'
        View glassBg = card.findViewById(R.id.nav_hud_glass_bg);
        View contentRow = card.findViewById(R.id.nav_hud_content_row);
        if (glassBg != null) {
            if (isHomescreenFocused) {
                glassBg.setVisibility(View.GONE);
            } else {
                glassBg.setVisibility(View.VISIBLE);
                if (contentRow != null) {
                    contentRow.post(() -> {
                        int w = contentRow.getWidth();
                        int h = contentRow.getHeight();
                        if (w > 0 && h > 0) {
                            android.view.ViewGroup.LayoutParams lp = glassBg.getLayoutParams();
                            if (lp.width != w || lp.height != h) {
                                lp.width = w;
                                lp.height = h;
                                glassBg.setLayoutParams(lp);
                            }
                            glassBg.invalidate();
                        }
                    });
                }
            }
        }
'@

$replaced = $false
if ($projText.Contains($oldBlock)) {
    $projText = $projText.Replace($oldBlock, $newBlock)
    $replaced = $true
} elseif ($projText.Contains($oldBlock.Replace("`r`n", "`n"))) {
    $projText = $projText.Replace($oldBlock.Replace("`r`n", "`n"), $newBlock)
    $replaced = $true
} else {
    $projText = [regex]::Replace(
        $projText,
        'View glassBg = card\.findViewById\(R\.id\.nav_hud_glass_bg\);\s*if \(glassBg != null\) \{\s*glassBg\.setVisibility\(isHomescreenFocused \? View\.GONE : View\.VISIBLE\);\s*\}',
        $newBlock.Trim()
    )
    $replaced = $true
}

Write-Utf8File $projPath $projText
Write-Host "Done! nav_hud_glass_bg now matches the exact measured size of the directions card over other apps."

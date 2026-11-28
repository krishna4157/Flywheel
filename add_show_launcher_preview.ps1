$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/java/io/benwiegand/projection/geargrinder")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Update ProjectionActivity.java to support EXTRA_PREVIEW_MODE
#    - Shows projection_root immediately (skips keyguard lock modal)
#    - Opens in landscape so it matches the car projection layout
#    - Pressing Back finishes preview and returns to normal MainActivity screen
# ==============================================================================

$projPath = "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $projPath))

if ($projText -notmatch 'import android\.content\.pm\.ActivityInfo;') {
    $projText = $projText -replace '(import android\.os\.Build;)', "`$1`nimport android.content.pm.ActivityInfo;"
}

if ($projText -notmatch 'EXTRA_PREVIEW_MODE') {
    # Add constant and field right inside ProjectionActivity class body
    $projText = $projText -replace '(public class ProjectionActivity extends [^{]+\{)', "`$1`n    public static final String EXTRA_PREVIEW_MODE = ""io.benwiegand.projection.geargrinder.PREVIEW_MODE"";`n    private boolean previewMode = false;"

    # Detect previewMode in onCreate right after super.onCreate(savedInstanceState);
    $projText = $projText.Replace(
        '        super.onCreate(savedInstanceState);',
        "        super.onCreate(savedInstanceState);`n        previewMode = getIntent() != null && getIntent().getBooleanExtra(EXTRA_PREVIEW_MODE, false);`n        if (previewMode) setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);"
    )

    # In previewMode, show projection_root immediately instead of hiding behind keyguardModal
    $projText = $projText.Replace(
        '        findViewById(R.id.projection_root).setVisibility(View.GONE);',
        '        findViewById(R.id.projection_root).setVisibility(previewMode ? View.VISIBLE : View.GONE);'
    )

    # Close keyguardModal immediately in previewMode
    $projText = $projText.Replace(
        '                .setMessage(R.string.keyguard_modal_instructions);',
        "                .setMessage(R.string.keyguard_modal_instructions);`n        if (previewMode) keyguardModal.close();"
    )

    # On Back press in previewMode, exit back to normal screen instead of swallowing Back
    $projText = $projText.Replace(
        '                Log.v(TAG, "back button consumed");',
        "                if (previewMode) { finish(); return; }`n                Log.v(TAG, ""back button consumed"");"
    )

    Write-Utf8File $projPath $projText
} else {
    Write-Host "Preview mode already present in ProjectionActivity.java"
}

# ==============================================================================
# 2. Add "Show Launcher" to the 3-dot menu in MainActivity.java (and menu XML if used)
# ==============================================================================

$mainPath = "app/src/main/java/io/benwiegand/projection/geargrinder/MainActivity.java"
$mainText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mainPath))

if ($mainText -notmatch 'MENU_SHOW_LAUNCHER_ID') {
    if ($mainText -notmatch 'import android\.content\.Intent;') {
        $mainText = $mainText -replace '(package [^;]+;)', "`$1`n`nimport android.content.Intent;"
    }
    if ($mainText -notmatch 'import android\.view\.Menu;') {
        $mainText = $mainText -replace '(package [^;]+;)', "`$1`nimport android.view.Menu;"
    }
    if ($mainText -notmatch 'import android\.view\.MenuItem;') {
        $mainText = $mainText -replace '(package [^;]+;)', "`$1`nimport android.view.MenuItem;"
    }

    $mainText = $mainText -replace '(public class MainActivity extends [^{]+\{)', "`$1`n    private static final int MENU_SHOW_LAUNCHER_ID = 9001;`n`n    private void openLauncherPreview() {`n        Intent intent = new Intent(this, ProjectionActivity.class);`n        intent.putExtra(ProjectionActivity.EXTRA_PREVIEW_MODE, true);`n        startActivity(intent);`n    }"

    $patchedMenu = $false

    # Case A: MainActivity uses PopupMenu
    if ($mainText -match 'popupMenu\.getMenu\(\)' -or $mainText -match 'new PopupMenu\(') {
        $mainText = $mainText -replace '(\w+\.getMenuInflater\(\)\.inflate\([^\)]+\);)', "`$1`n        popupMenu.getMenu().add(Menu.NONE, MENU_SHOW_LAUNCHER_ID, Menu.NONE, ""Show Launcher"");"
        $mainText = $mainText -replace '(setOnMenuItemClickListener\([^\->]+->\s*\{)', "`$1`n            if (item.getItemId() == MENU_SHOW_LAUNCHER_ID) { openLauncherPreview(); return true; }"
        $patchedMenu = $true
    }

    # Case B: MainActivity uses standard ActionBar / Toolbar onCreateOptionsMenu + onOptionsItemSelected
    if (-not $patchedMenu) {
        if ($mainText -match 'onCreateOptionsMenu\s*\(\s*Menu\s+(\w+)\s*\)\s*\{') {
            $menuVar = $Matches[1]
            $mainText = $mainText -replace '(onCreateOptionsMenu\s*\(\s*Menu\s+\w+\s*\)\s*\{)', "`$1`n        $menuVar.add(Menu.NONE, MENU_SHOW_LAUNCHER_ID, Menu.NONE, ""Show Launcher"").setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);"
        } else {
            # Inject onCreateOptionsMenu right before the final closing brace of MainActivity
            $idx = $mainText.LastIndexOf("}")
            $injectCreate = @"

    @Override
    public boolean onCreateOptionsMenu(Menu menu) {
        boolean handled = super.onCreateOptionsMenu(menu);
        menu.add(Menu.NONE, MENU_SHOW_LAUNCHER_ID, Menu.NONE, "Show Launcher")
                .setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);
        return true;
    }
"@
            $mainText = $mainText.Substring(0, $idx) + $injectCreate + "`n}"
        }

        if ($mainText -match 'onOptionsItemSelected\s*\([^)]*MenuItem\s+(\w+)\s*\)\s*\{') {
            $itemVar = $Matches[1]
            $mainText = $mainText -replace '(onOptionsItemSelected\s*\([^)]*MenuItem\s+\w+\s*\)\s*\{)', "`$1`n        if ($itemVar.getItemId() == MENU_SHOW_LAUNCHER_ID) { openLauncherPreview(); return true; }"
        } else {
            $idx = $mainText.LastIndexOf("}")
            $injectSelect = @"

    @Override
    public boolean onOptionsItemSelected(MenuItem item) {
        if (item.getItemId() == MENU_SHOW_LAUNCHER_ID) {
            openLauncherPreview();
            return true;
        }
        return super.onOptionsItemSelected(item);
    }
"@
            $mainText = $mainText.Substring(0, $idx) + $injectSelect + "`n}"
        }
        $patchedMenu = $true
    }

    Write-Utf8File $mainPath $mainText
} else {
    Write-Host "Show Launcher menu option already present in MainActivity.java"
}

Write-Host ""
Write-Host "Done! 'Show Launcher' has been added to the 3-dot menu. Rebuild and reinstall the APK to test it."

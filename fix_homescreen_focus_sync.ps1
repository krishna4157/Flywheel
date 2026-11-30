$ErrorActionPreference = "Stop"

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
if (-not (Test-Path $projPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$java = [System.IO.File]::ReadAllText($projPath)

# 1. Ensure showAppContentAndHideMediaCard() ALWAYS sets isHomescreenFocused = false
if ($java -notmatch 'private void showAppContentAndHideMediaCard\(\)\s*\{\s*isHomescreenFocused = false;') {
    $java = $java.Replace(
        '    private void showAppContentAndHideMediaCard() {',
        "    private void showAppContentAndHideMediaCard() {`n        isHomescreenFocused = false;"
    )
}

# 2. Ensure goToLauncherHome() ALWAYS sets isHomescreenFocused = true
if ($java -notmatch 'private void goToLauncherHome\(\)\s*\{\s*isHomescreenFocused = true;') {
    $java = $java.Replace(
        '    private void goToLauncherHome() {',
        "    private void goToLauncherHome() {`n        isHomescreenFocused = true;"
    )
}

# 3. Call showAppContentAndHideMediaCard() in onAppSelected(AppRecord app)
if ($java -notmatch 'taskManager\.dynamicOpenSingle\(app\);\s*showAppContentAndHideMediaCard\(\);') {
    $java = $java.Replace(
        '        taskManager.dynamicOpenSingle(app);',
        "        taskManager.dynamicOpenSingle(app);`n        showAppContentAndHideMediaCard();"
    )
}

# 4. Also hook content_frame hierarchy changes so opening/switching/closing ANY app
#    (from App Drawer, Dock, or Media Card) ALWAYS syncs homescreen vs app focus!
if ($java -notmatch 'setOnHierarchyChangeListener') {
    $hook = @'
        View cf = findViewById(R.id.content_frame);
        if (cf instanceof android.view.ViewGroup cfGroup) {
            cfGroup.setOnHierarchyChangeListener(new android.view.ViewGroup.OnHierarchyChangeListener() {
                @Override
                public void onChildViewAdded(View parent, View child) {
                    showAppContentAndHideMediaCard();
                }

                @Override
                public void onChildViewRemoved(View parent, View child) {
                    if (cfGroup.getChildCount() == 0) {
                        goToLauncherHome();
                    }
                }
            });
        }

        setupFloorColorPicker();
'@
    $java = $java.Replace('        setupFloorColorPicker();', $hook)
}

# 5. Double-check actual content_frame state inside updateTopRightNavHud so it can never be out of sync
$java = $java.Replace(
    '        View contentRow = card.findViewById(R.id.nav_hud_content_row);',
    "        View cfCheck = findViewById(R.id.content_frame);`n        boolean onLauncher = isHomescreenFocused && (cfCheck == null || cfCheck.getVisibility() != View.VISIBLE || ((android.view.ViewGroup) cfCheck).getChildCount() == 0);`n        isHomescreenFocused = onLauncher;`n        View contentRow = card.findViewById(R.id.nav_hud_content_row);"
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($projPath, $java, $utf8NoBom)
Write-Host "Updated: ProjectionActivity.java"
Write-Host "Done! Opening any app now properly flips isHomescreenFocused=false -> shows dark glass nav card + arrow, hides palette/wheel buttons, and pauses 3D WebView."

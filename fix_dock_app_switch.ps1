$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# 1. Make showAppContentAndHideMediaCard() public in ProjectionActivity.java
$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$projText = [System.IO.File]::ReadAllText($projPath)
$projText = $projText.Replace(
    'private void showAppContentAndHideMediaCard()',
    'public void showAppContentAndHideMediaCard()'
)
[System.IO.File]::WriteAllText($projPath, $projText, $utf8NoBom)
Write-Host "Updated: ProjectionActivity.java"

# 2. Call showAppContentAndHideMediaCard() when tapping ANY app icon on the bottom dock (AppDock.java)
$dockPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/AppDock.java"
$dockText = [System.IO.File]::ReadAllText($dockPath)
if ($dockText -notmatch 'showAppContentAndHideMediaCard') {
    $dockText = $dockText.Replace(
        'View mc = rootWin.findViewById(R.id.media_controls); if (mc != null) mc.setVisibility(View.GONE);',
        'View mc = rootWin.findViewById(R.id.media_controls); if (mc != null) mc.setVisibility(View.GONE); if (rootView.getContext() instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.showAppContentAndHideMediaCard();'
    )
    [System.IO.File]::WriteAllText($dockPath, $dockText, $utf8NoBom)
    Write-Host "Updated: AppDock.java"
}

# 3. Also call showAppContentAndHideMediaCard() when opening music from the floating MediaControlsWidget
$mcwPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
$mcwText = [System.IO.File]::ReadAllText($mcwPath)
if ($mcwText -notmatch 'showAppContentAndHideMediaCard') {
    $mcwText = $mcwText.Replace(
        'if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false);',
        'if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.showAppContentAndHideMediaCard();'
    )
    [System.IO.File]::WriteAllText($mcwPath, $mcwText, $utf8NoBom)
    Write-Host "Updated: MediaControlsWidget.java"
}

Write-Host "Done! Tapping any app from the bottom dock, app drawer, or music card now shows the dark glass nav card + arrow and hides launcher buttons."

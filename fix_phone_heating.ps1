$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ==============================================================================
# 1. FIX MASSIVE LEAK in MediaControlsWidget.java:
#    `this::onActiveMediaSessionsChanged` created a new lambda on every call,
#    so removeOnActiveSessionsChangedListener() NEVER unregistered it — leaking
#    25+ ProjectionActivity instances and spawning 25+ threads on every song event!
# ==============================================================================

$mcwPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
if (-not (Test-Path $mcwPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$mcw = [System.IO.File]::ReadAllText($mcwPath)

if ($mcw -notmatch 'sessionsChangedListener') {
    $mcw = $mcw.Replace(
        '    private final MediaSessionManager mediaSessionManager;',
        "    private final MediaSessionManager mediaSessionManager;`n    private final MediaSessionManager.OnActiveSessionsChangedListener sessionsChangedListener = this::onActiveMediaSessionsChanged;"
    )
    $mcw = $mcw.Replace(
        'mediaSessionManager.addOnActiveSessionsChangedListener(this::onActiveMediaSessionsChanged, notificationListenerComponent, handler);',
        'mediaSessionManager.addOnActiveSessionsChangedListener(sessionsChangedListener, notificationListenerComponent, handler);'
    )
    $mcw = $mcw.Replace(
        'mediaSessionManager.removeOnActiveSessionsChangedListener(this::onActiveMediaSessionsChanged);',
        "handler.removeCallbacks(pendingRevertLightTask);`n        mediaSessionManager.removeOnActiveSessionsChangedListener(sessionsChangedListener);"
    )
    # Also destroy old sessions that are no longer active
    $mcw = $mcw.Replace(
        "        for (MediaController controller : mediaControllers) {",
        "        java.util.Set<MediaSession.Token> activeTokens = new java.util.HashSet<>();`n        for (MediaController c : mediaControllers) activeTokens.add(c.getSessionToken());`n        for (SessionWrapper oldSession : oldSessions) { if (!activeTokens.contains(oldSession.getToken())) oldSession.destroy(); }`n        for (MediaController controller : mediaControllers) {"
    )
    [System.IO.File]::WriteAllText($mcwPath, $mcw, $utf8NoBom)
    Write-Host "Fixed: MediaControlsWidget.java (eliminated 25x listener & thread-storm leak)"
} else {
    Write-Host "MediaControlsWidget listener leak already fixed."
}

# ==============================================================================
# 2. Cleanly detach homeScreenWebView before destroy() in ProjectionActivity.java
# ==============================================================================

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
$proj = [System.IO.File]::ReadAllText($projPath)
if ($proj -notmatch 'removeView\(homeScreenWebView\)') {
    $proj = $proj.Replace(
        'homeScreenWebView.destroy();',
        'if (homeScreenWebView.getParent() instanceof android.view.ViewGroup p) p.removeView(homeScreenWebView); homeScreenWebView.onPause(); homeScreenWebView.destroy();'
    )
    [System.IO.File]::WriteAllText($projPath, $proj, $utf8NoBom)
    Write-Host "Fixed: ProjectionActivity.java (clean WebView detach before destroy)"
}

# ==============================================================================
# 3. Cut 3D GPU heat in model.js without losing visual quality:
#    - Bake static 2048x2048 shadow map once instead of re-rendering every frame
#    - Cap render rate cleanly to ~30fps (matches VF7 30Hz projection stream)
#    - Set pixelRatio cap to 1.2 (crisp look, ~36% fewer GPU fragments than 1.5)
# ==============================================================================

$modelPath = Join-Path (Get-Location) "app/src/main/assets/homescreen/model.js"
$js = [System.IO.File]::ReadAllText($modelPath)

$js = $js.Replace(
    'this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));',
    'this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.2));'
)

if ($js -notmatch 'shadowMap\.autoUpdate = false') {
    $js = $js.Replace(
        'this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;',
        "this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;`n    this.renderer.shadowMap.autoUpdate = false;`n    this.renderer.shadowMap.needsUpdate = true;"
    )
    $js = $js.Replace(
        'this.createFloorReflection();',
        "this.createFloorReflection();`n    this.renderer.shadowMap.needsUpdate = true;"
    )
}

if ($js -notmatch '_lastFrameTs') {
    $js = $js.Replace(
        'this.renderer.render(this.scene, this.camera);',
        'const _now = performance.now(); if (!this._lastFrameTs || (_now - this._lastFrameTs) >= 32) { this._lastFrameTs = _now; this.renderer.render(this.scene, this.camera); }'
    )
}

[System.IO.File]::WriteAllText($modelPath, $js, $utf8NoBom)
Write-Host "Updated: model.js (static shadow bake + 30fps render cap + 1.2 DPR cap)"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $modelPath
    if ($LASTEXITCODE -eq 0) { Write-Host "model.js syntax check PASSED!" }
}

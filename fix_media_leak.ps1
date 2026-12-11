$file = "app\src\main\java\io\benwiegand\projection\geargrinder\projection\ui\MediaControlsWidget.java"
$content = Get-Content -Path $file -Raw -Encoding UTF8

# Backup to TEMP (outside app\src so Gradle ignores it)
Copy-Item -Path $file -Destination "$env:TEMP\MediaControlsWidget.java.bak" -Force

$addOld = 'mediaSessionManager.addOnActiveSessionsChangedListener(this::onActiveMediaSessionsChanged, notificationListenerComponent, handler);'
$addNew = 'mediaSessionManager.addOnActiveSessionsChangedListener(activeSessionsChangedListener, notificationListenerComponent, handler);'

if ($content -notmatch [regex]::Escape($addOld)) {
    Write-Error "Could not find addOnActiveSessionsChangedListener line."
    exit 1
}

# 1. Use the stored listener instance when registering
$content = $content.Replace($addOld, $addNew)

# 2. Store a single listener reference + destroyed flag, unregister it, and clear sessions
$destroyPattern = '(?s)public void destroy\(\)\s*\{\s*mediaSessionManager\.removeOnActiveSessionsChangedListener\(this::onActiveMediaSessionsChanged\);\s*for \(SessionWrapper session : orderedMediaSessions\)\s*session\.destroy\(\);\s*\}'
$destroyReplacement = @'
private final MediaSessionManager.OnActiveSessionsChangedListener activeSessionsChangedListener = this::onActiveMediaSessionsChanged;
    private boolean destroyed = false;

    public void destroy() {
        destroyed = true;
        mediaSessionManager.removeOnActiveSessionsChangedListener(activeSessionsChangedListener);
        for (SessionWrapper session : orderedMediaSessions)
            session.destroy();
        orderedMediaSessions.clear();
    }
'@

if ($content -notmatch $destroyPattern) {
    Write-Error "Could not match destroy() block."
    exit 1
}
$content = ([regex]$destroyPattern).Replace($content, $destroyReplacement, 1)

# 3. Ignore any queued callback that fires after destroy()
$callbackPattern = '(void\s+onActiveMediaSessionsChanged\([^)]*\)\s*\{)'
if ($content -match $callbackPattern) {
    $content = ([regex]$callbackPattern).Replace($content, "`$1`r`n        if (destroyed) return;", 1)
}

[System.IO.File]::WriteAllText((Resolve-Path $file), $content, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Patched MediaControlsWidget.java successfully. Backup saved to $env:TEMP\MediaControlsWidget.java.bak"
Select-String -Path $file -Pattern 'activeSessionsChangedListener|destroyed|public void destroy|onActiveMediaSessionsChanged' -Context 0,2
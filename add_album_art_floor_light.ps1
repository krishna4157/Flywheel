$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ==============================================================================
# 1. Add setDynamicMediaLightColor(hex) in ProjectionActivity.java
#    - Uses album-art color while a song is playing
#    - Reverts to user's selectedFloorColorHex when paused / stopped / no song
# ==============================================================================

$projPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/ProjectionActivity.java"
if (-not (Test-Path $projPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$projText = [System.IO.File]::ReadAllText($projPath)
if ($projText -notmatch 'setDynamicMediaLightColor') {
    $projText = $projText.Replace(
        '    private String selectedFloorColorHex = "#B39598";',
        "    private String selectedFloorColorHex = `"#B39598`";`n    private String activeMediaLightHex = null;"
    )

    $projText = $projText.Replace(
        'homeScreenWebView.postDelayed(() -> applyFloorLightColorToWebView(selectedFloorColorHex), 1800);',
        'homeScreenWebView.postDelayed(this::applyEffectiveFloorLightColor, 1800);'
    )
    $projText = $projText.Replace(
        'homeScreenWebView.postDelayed(() -> applyFloorLightColorToWebView(selectedFloorColorHex), 4000);',
        'homeScreenWebView.postDelayed(this::applyEffectiveFloorLightColor, 4000);'
    )

    $mediaColorApi = @'
    public void setDynamicMediaLightColor(String hex) {
        activeMediaLightHex = hex;
        applyEffectiveFloorLightColor();
    }

    private void applyEffectiveFloorLightColor() {
        String effective = (activeMediaLightHex != null && !activeMediaLightHex.isEmpty())
                ? activeMediaLightHex
                : selectedFloorColorHex;
        applyFloorLightColorToWebView(effective);
    }

    private void applyFloorLightColorToWebView(String hex) {
'@
    $projText = $projText.Replace(
        '    private void applyFloorLightColorToWebView(String hex) {',
        $mediaColorApi
    )
    [System.IO.File]::WriteAllText($projPath, $projText, $utf8NoBom)
    Write-Host "Updated: ProjectionActivity.java"
} else {
    Write-Host "setDynamicMediaLightColor already present in ProjectionActivity.java"
}

# ==============================================================================
# 2. Extract vibrant album-art color in MediaControlsWidget.java and sync with
#    ProjectionActivity when playing vs paused/stopped
# ==============================================================================

$mcwPath = Join-Path (Get-Location) "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
$mcwText = [System.IO.File]::ReadAllText($mcwPath)

if ($mcwText -notmatch 'extractVibrantHex') {
    $mcwText = $mcwText.Replace(
        '    private Object artLoadToken = new Object();',
        "    private Object artLoadToken = new Object();`n    private String lastExtractedArtHex = null;`n    private boolean lastSessionPlaying = false;"
    )

    # Sync when playback state changes (play <-> pause)
    $mcwText = $mcwText.Replace(
        '        playPauseButton.setImageResource(session.isPlaying() ? R.drawable.pause : R.drawable.play_arrow);',
        "        playPauseButton.setImageResource(session.isPlaying() ? R.drawable.pause : R.drawable.play_arrow);`n        lastSessionPlaying = session.isPlaying();`n        syncFloorLightWithMedia();"
    )

    # Clear art color when metadata is null
    $mcwText = $mcwText.Replace(
        '        if (metadata == null) return;',
        "        if (metadata == null) { lastExtractedArtHex = null; syncFloorLightWithMedia(); return; }"
    )

    # Extract vibrant color right when album art bitmap finishes loading
    $mcwText = $mcwText.Replace(
        '            artImageView.setImageBitmap(bitmap);',
        "            artImageView.setImageBitmap(bitmap);`n            lastExtractedArtHex = extractVibrantHex(bitmap);`n            syncFloorLightWithMedia();"
    )

    # Revert to user's selected color when no active media session exists
    $mcwText = $mcwText.Replace(
        "            updateMetadata(null);`r`n            showEmptyState();",
        "            lastSessionPlaying = false;`r`n            lastExtractedArtHex = null;`r`n            syncFloorLightWithMedia();`r`n            updateMetadata(null);`r`n            showEmptyState();"
    )
    $mcwText = $mcwText.Replace(
        "            updateMetadata(null);`n            showEmptyState();",
        "            lastSessionPlaying = false;`n            lastExtractedArtHex = null;`n            syncFloorLightWithMedia();`n            updateMetadata(null);`n            showEmptyState();"
    )

    # Add syncFloorLightWithMedia() & fast HSV vibrant color extractor before updateNowPlaying()
    $extractorHelpers = @'
    private void syncFloorLightWithMedia() {
        if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) {
            pa.setDynamicMediaLightColor(lastSessionPlaying ? lastExtractedArtHex : null);
        }
    }

    private static String extractVibrantHex(Bitmap bmp) {
        if (bmp == null || bmp.getWidth() <= 0 || bmp.getHeight() <= 0) return null;
        int w = bmp.getWidth();
        int h = bmp.getHeight();
        int stepX = Math.max(1, w / 12);
        int stepY = Math.max(1, h / 12);
        float[] hsv = new float[3];

        // 12 hue buckets (30 deg each) weighted by saturation * brightness so vibrant album accents win
        float[] bucketWeight = new float[12];
        float[] bucketR = new float[12];
        float[] bucketG = new float[12];
        float[] bucketB = new float[12];

        for (int y = 0; y < h; y += stepY) {
            for (int x = 0; x < w; x += stepX) {
                int px = bmp.getPixel(x, y);
                int a = (px >>> 24) & 0xFF;
                if (a < 128) continue;
                android.graphics.Color.colorToHSV(px, hsv);
                float sat = hsv[1];
                float val = hsv[2];
                // Skip very dark or washed-out neutral pixels
                if (val < 0.16f || sat < 0.14f) continue;

                int bucket = Math.min(11, (int) (hsv[0] / 30f));
                float weight = sat * sat * (0.4f + 0.6f * val);
                bucketWeight[bucket] += weight;
                bucketR[bucket] += ((px >> 16) & 0xFF) * weight;
                bucketG[bucket] += ((px >> 8) & 0xFF) * weight;
                bucketB[bucket] += (px & 0xFF) * weight;
            }
        }

        int best = -1;
        float maxW = 0f;
        for (int i = 0; i < 12; i++) {
            if (bucketWeight[i] > maxW) {
                maxW = bucketWeight[i];
                best = i;
            }
        }

        if (best < 0 || maxW <= 0f) {
            // Monochrome / B&W album cover fallback: soft studio silver-white
            return "#D0D8E4";
        }

        int r = Math.min(255, Math.round(bucketR[best] / maxW));
        int g = Math.min(255, Math.round(bucketG[best] / maxW));
        int b = Math.min(255, Math.round(bucketB[best] / maxW));

        // Lift brightness slightly so dark album art still glows nicely on the showroom floor & top ray
        android.graphics.Color.RGBToHSV(r, g, b, hsv);
        hsv[1] = Math.min(1.0f, Math.max(hsv[1], 0.55f));
        hsv[2] = Math.max(hsv[2], 0.78f);
        int vivid = android.graphics.Color.HSVToColor(hsv);
        return String.format(java.util.Locale.US, "#%06X", (0xFFFFFF & vivid));
    }

    private void updateNowPlaying() {
'@
    $mcwText = $mcwText.Replace('    private void updateNowPlaying() {', $extractorHelpers)
    [System.IO.File]::WriteAllText($mcwPath, $mcwText, $utf8NoBom)
    Write-Host "Updated: MediaControlsWidget.java"
} else {
    Write-Host "Album-art floor light extractor already present in MediaControlsWidget.java"
}

Write-Host ""
Write-Host "Done! Playing a song now syncs both the floor spotlight & overhead ray to the album art's vibrant accent color, and reverts to your selected color whenever paused or stopped."

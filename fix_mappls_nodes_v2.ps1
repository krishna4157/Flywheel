$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/res/xml/mappls_accessibility_config.xml")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# 1. Add android:isAccessibilityTool="true" so Android 14-17 doesn't hide views
Write-Utf8File "app/src/main/res/xml/mappls_accessibility_config.xml" @'
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeWindowContentChanged|typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault|flagRetrieveInteractiveWindows|flagReportViewIds|flagIncludeNotImportantViews"
    android:canRetrieveWindowContent="true"
    android:isAccessibilityTool="true"
    android:notificationTimeout="500"
    android:packageNames="com.mmi.maps" />
'@

# 2. Move polling off main thread + remove r.bottom > 0 filter + log tree node count
Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/MapplsNavAccessibilityService.java" @'
package io.benwiegand.projection.geargrinder;

import android.accessibilityservice.AccessibilityService;
import android.graphics.Rect;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.util.Log;
import android.util.SparseArray;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import io.benwiegand.projection.geargrinder.channel.NavigationBridge;

public class MapplsNavAccessibilityService extends AccessibilityService {
    private static final String TAG = "MapplsNavReader";
    private static final String MAPPLS_PKG = "com.mmi.maps";

    private static final long POLL_INTERVAL_MS = 1200L;
    private static final long NAV_END_GRACE_MS = 8000L;

    private static final Pattern DISTANCE_PATTERN = Pattern.compile(
            "(\\d+(?:[.,]\\d+)?)[\\s\\u00A0]*(km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\b",
            Pattern.CASE_INSENSITIVE
    );

    private static final Pattern EXIT_NUM_PATTERN = Pattern.compile(
            "\\b(\\d+)(?:st|nd|rd|th)\\s+exit\\b",
            Pattern.CASE_INSENSITIVE
    );

    private HandlerThread pollThread;
    private Handler pollHandler;
    private long lastLogMs = 0L;
    private long lastDiagMs = 0L;
    private long lastValidNavMs = 0L;
    private boolean mapplsNavActive = false;

    private final Runnable pollTask = new Runnable() {
        @Override
        public void run() {
            scanMapplsWindows();
            if (pollHandler != null) {
                pollHandler.postDelayed(this, POLL_INTERVAL_MS);
            }
        }
    };

    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        Log.i(TAG, "MapplsNavAccessibilityService connected — starting background poll");
        if (pollThread == null) {
            pollThread = new HandlerThread("MapplsNavPoll");
            pollThread.start();
            pollHandler = new Handler(pollThread.getLooper());
        }
        pollHandler.removeCallbacks(pollTask);
        pollHandler.postDelayed(pollTask, POLL_INTERVAL_MS);
    }

    @Override
    public void onDestroy() {
        if (pollHandler != null) pollHandler.removeCallbacks(pollTask);
        if (pollThread != null) {
            pollThread.quitSafely();
            pollThread = null;
            pollHandler = null;
        }
        super.onDestroy();
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        // Polling on background thread handles virtual displays cleanly without blocking UI
    }

    @Override
    public void onInterrupt() {
        Log.i(TAG, "MapplsNavAccessibilityService interrupted");
    }

    private void scanMapplsWindows() {
        long now = System.currentTimeMillis();
        AccessibilityNodeInfo root = findMapplsRoot(now);
        if (root == null) return;

        try {
            Rect rootBounds = new Rect();
            root.getBoundsInScreen(rootBounds);
            int maxBannerY = rootBounds.height() > 100
                    ? rootBounds.top + (int) (rootBounds.height() * 0.55f)
                    : Integer.MAX_VALUE;

            List<String> topTexts = new ArrayList<>();
            List<String> allTexts = new ArrayList<>();
            List<String> debugNodes = new ArrayList<>();
            int[] visited = new int[]{0};

            collectNodes(root, maxBannerY, topTexts, allTexts, debugNodes, visited, 0);

            if (now - lastLogMs > 3000L) {
                lastLogMs = now;
                Log.i(TAG, "Mappls children=" + root.getChildCount()
                        + " visited=" + visited[0]
                        + " bounds=" + rootBounds
                        + " nodes(" + debugNodes.size() + ")=" + debugNodes);
            }

            List<String> candidates = !topTexts.isEmpty() ? topTexts : allTexts;
            if (!tryParseAndPost(candidates, now)) {
                if (mapplsNavActive && (now - lastValidNavMs) > NAV_END_GRACE_MS) {
                    mapplsNavActive = false;
                    Log.i(TAG, "Mappls navigation ended (no turn banner visible)");
                    NavigationBridge.postEnded();
                }
            }
        } catch (Throwable t) {
            Log.w(TAG, "Error scanning Mappls UI: " + t.getMessage());
        }
    }

    private AccessibilityNodeInfo findMapplsRoot(long now) {
        List<String> seenSummary = null;
        boolean logDiag = (now - lastDiagMs) > 5000L;
        if (logDiag) seenSummary = new ArrayList<>();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            SparseArray<List<AccessibilityWindowInfo>> all = getWindowsOnAllDisplays();
            if (all != null) {
                for (int i = 0; i < all.size(); i++) {
                    int displayId = all.keyAt(i);
                    List<AccessibilityWindowInfo> windows = all.valueAt(i);
                    if (windows == null) continue;
                    for (AccessibilityWindowInfo w : windows) {
                        AccessibilityNodeInfo root = w.getRoot();
                        String pkg = root != null ? String.valueOf(root.getPackageName()) : "null";
                        if (logDiag) seenSummary.add("d" + displayId + ":" + pkg);
                        if (root != null && MAPPLS_PKG.equals(pkg)) {
                            return root;
                        }
                    }
                }
            }
        }

        if (logDiag) {
            lastDiagMs = now;
            Log.i(TAG, "Poll windows (Mappls not found): " + seenSummary);
        }

        AccessibilityNodeInfo active = getRootInActiveWindow();
        if (active != null && MAPPLS_PKG.equals(String.valueOf(active.getPackageName()))) {
            return active;
        }
        return null;
    }

    private void collectNodes(
            AccessibilityNodeInfo node,
            int maxBannerY,
            List<String> topTexts,
            List<String> allTexts,
            List<String> debugNodes,
            int[] visited,
            int depth
    ) {
        if (node == null || depth > 40 || visited[0] > 400) return;
        visited[0]++;

        Rect r = new Rect();
        node.getBoundsInScreen(r);

        String text = node.getText() != null ? node.getText().toString().trim() : "";
        String desc = node.getContentDescription() != null ? node.getContentDescription().toString().trim() : "";
        String viewId = node.getViewIdResourceName() != null ? node.getViewIdResourceName() : "";
        String shortId = viewId.contains("/") ? viewId.substring(viewId.indexOf('/') + 1) : viewId;

        boolean inTopRegion = (maxBannerY == Integer.MAX_VALUE)
                || (r.top <= maxBannerY)
                || (r.left == 0 && r.top == 0 && r.right == 0 && r.bottom == 0);

        String value = !text.isEmpty() ? text : desc;
        if (!value.isEmpty()) {
            if (!allTexts.contains(value)) allTexts.add(value);
            if (inTopRegion && !topTexts.contains(value)) topTexts.add(value);
            if (debugNodes.size() < 25) {
                debugNodes.add("[" + shortId + " y=" + r.top + "]=\"" + value + "\"");
            }
        }

        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            collectNodes(node.getChild(i), maxBannerY, topTexts, allTexts, debugNodes, visited, depth + 1);
        }
    }

    private boolean tryParseAndPost(List<String> texts, long now) {
        if (texts.isEmpty()) return false;

        String distCandidate = null;
        String instructionCandidate = null;
        String roadCandidate = null;

        for (String s : texts) {
            String low = s.toLowerCase(Locale.US);
            if (low.contains("search") || low.startsWith("eta") || low.matches("^\\d{1,2}:\\d{2}.*")) {
                continue;
            }
            if (distCandidate == null && DISTANCE_PATTERN.matcher(s).find()) {
                distCandidate = s;
                continue;
            }
            if (instructionCandidate == null && isLikelyDirectionOrRoad(s)) {
                instructionCandidate = s;
            } else if (roadCandidate == null && isLikelyDirectionOrRoad(s)) {
                roadCandidate = s;
            }
        }

        if (distCandidate == null) return false;

        Matcher dm = DISTANCE_PATTERN.matcher(distCandidate);
        if (!dm.find()) return false;

        int distanceMeters = 0;
        String displayDistText = "0";
        int displayUnit = 1;
        try {
            String numStr = dm.group(1).replace(',', '.');
            double val = Double.parseDouble(numStr);
            String unit = dm.group(2).toLowerCase(Locale.US);
            displayDistText = numStr;
            if (unit.startsWith("km") || unit.startsWith("kilometer")) {
                distanceMeters = (int) Math.round(val * 1000.0);
                displayUnit = (val < 10.0) ? 3 : 2;
            } else if (unit.startsWith("mi")) {
                distanceMeters = (int) Math.round(val * 1609.34);
                displayUnit = (val < 10.0) ? 5 : 4;
            } else if (unit.startsWith("ft") || unit.startsWith("feet")) {
                distanceMeters = (int) Math.round(val * 0.3048);
                displayUnit = 6;
            } else if (unit.startsWith("yd") || unit.startsWith("yard")) {
                distanceMeters = (int) Math.round(val * 0.9144);
                displayUnit = 7;
            } else {
                distanceMeters = (int) Math.round(val);
                displayUnit = 1;
            }
        } catch (NumberFormatException ignored) {}

        String combined = (distCandidate + " "
                + (instructionCandidate != null ? instructionCandidate : "") + " "
                + (roadCandidate != null ? roadCandidate : "")).trim();
        String lower = combined.toLowerCase(Locale.US);

        boolean isLeft = lower.contains("left");
        boolean isRight = lower.contains("right");
        int turnSide = isLeft ? 1 : (isRight ? 2 : 3);
        int turnNumber = 0;

        Matcher em = EXIT_NUM_PATTERN.matcher(lower);
        if (em.find()) {
            try { turnNumber = Integer.parseInt(em.group(1)); } catch (NumberFormatException ignored) {}
        }

        int maneuverType;
        if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("u turn")) {
            maneuverType = isRight ? 12 : 11;
        } else if (lower.contains("roundabout")) {
            maneuverType = 32;
        } else if (lower.contains("sharp")) {
            maneuverType = isLeft ? 9 : 10;
        } else if (lower.contains("slight") || lower.contains("bear")) {
            maneuverType = isLeft ? 5 : 6;
        } else if (lower.contains("off-ramp") || lower.contains("take the exit") || lower.contains("exit")) {
            maneuverType = isLeft ? 23 : 24;
        } else if (lower.contains("on-ramp") || lower.contains("ramp")) {
            maneuverType = isLeft ? 15 : 16;
        } else if (lower.contains("merge")) {
            maneuverType = isLeft ? 27 : (isRight ? 28 : 29);
        } else if (lower.contains("fork")) {
            maneuverType = isLeft ? 25 : 26;
        } else if (lower.contains("keep left")) {
            maneuverType = 3;
        } else if (lower.contains("keep right")) {
            maneuverType = 4;
        } else if (lower.contains("destination") || lower.contains("arrive") || lower.contains("arrived")) {
            maneuverType = isLeft ? 41 : (isRight ? 42 : 39);
        } else if (isLeft) {
            maneuverType = 7;
        } else if (isRight) {
            maneuverType = 8;
        } else if (lower.contains("head ") || lower.contains("depart")) {
            maneuverType = 1;
        } else {
            maneuverType = 36; // STRAIGHT
        }

        String instructionText = instructionCandidate != null ? instructionCandidate : "Continue";
        String roadName = roadCandidate != null ? roadCandidate : instructionText;
        roadName = roadName.replaceAll("(?i)^\\s*(?:towards?|onto)\\s+", "").trim();
        if (roadName.length() > 64) roadName = roadName.substring(0, 64);

        mapplsNavActive = true;
        lastValidNavMs = now;
        Log.i(TAG, "Posting Mappls nav: dist=" + displayDistText + " unit=" + displayUnit
                + " maneuver=" + maneuverType + " instr=\"" + instructionText + "\" road=\"" + roadName + "\"");
        NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                roadName, instructionText, "", maneuverType, turnSide, turnNumber,
                distanceMeters, displayDistText, displayUnit
        ));
        return true;
    }

    private static boolean isLikelyDirectionOrRoad(String s) {
        if (s == null || s.length() < 2) return false;
        String low = s.toLowerCase(Locale.US);
        if (low.matches("^\\d+$") || low.contains("km/h") || low.contains("mph")) return false;
        if (low.equals("mute") || low.equals("re-center") || low.equals("recenter")
                || low.equals("exit") || low.equals("stop")) return false;
        return true;
    }
}
'@

Write-Host ""
Write-Host "Done! Moved Mappls polling to background thread, removed r.bottom>0 filter, added isAccessibilityTool=true."

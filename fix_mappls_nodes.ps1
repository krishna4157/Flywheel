$ErrorActionPreference = "Stop"

$svcPath = "app/src/main/java/io/benwiegand/projection/geargrinder/MapplsNavAccessibilityService.java"
if (-not (Test-Path $svcPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$content = @'
package io.benwiegand.projection.geargrinder;

import android.accessibilityservice.AccessibilityService;
import android.graphics.Rect;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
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

    private final Handler handler = new Handler(Looper.getMainLooper());
    private long lastLogMs = 0L;
    private long lastDiagMs = 0L;
    private long lastValidNavMs = 0L;
    private boolean mapplsNavActive = false;

    private final Runnable pollTask = new Runnable() {
        @Override
        public void run() {
            scanMapplsWindows(null);
            handler.postDelayed(this, POLL_INTERVAL_MS);
        }
    };

    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        Log.i(TAG, "MapplsNavAccessibilityService connected — starting multi-display poll");
        handler.removeCallbacks(pollTask);
        handler.postDelayed(pollTask, POLL_INTERVAL_MS);
    }

    @Override
    public void onDestroy() {
        handler.removeCallbacks(pollTask);
        super.onDestroy();
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null) return;
        CharSequence pkgCs = event.getPackageName();
        if (pkgCs != null && MAPPLS_PKG.equals(pkgCs.toString())) {
            scanMapplsWindows(event);
        }
    }

    @Override
    public void onInterrupt() {
        Log.i(TAG, "MapplsNavAccessibilityService interrupted");
    }

    private void scanMapplsWindows(AccessibilityEvent event) {
        long now = System.currentTimeMillis();
        AccessibilityNodeInfo root = findMapplsRoot(event, now);
        if (root == null) return;

        try {
            Rect rootBounds = new Rect();
            root.getBoundsInScreen(rootBounds);
            int maxBannerY = rootBounds.height() > 100
                    ? rootBounds.top + (int) (rootBounds.height() * 0.50f)
                    : Integer.MAX_VALUE;

            List<String> topTexts = new ArrayList<>();
            List<String> debugNodes = new ArrayList<>();
            collectTopNodes(root, maxBannerY, topTexts, debugNodes, 0);

            if (now - lastLogMs > 3000L) {
                lastLogMs = now;
                Log.i(TAG, "Mappls rootBounds=" + rootBounds + " topNodes(" + debugNodes.size() + ")=" + debugNodes);
            }

            if (!tryParseAndPost(topTexts, now)) {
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

    private AccessibilityNodeInfo findMapplsRoot(AccessibilityEvent event, long now) {
        if (event != null) {
            AccessibilityNodeInfo src = event.getSource();
            if (src != null) {
                AccessibilityNodeInfo cur = src;
                int guard = 0;
                while (cur.getParent() != null && guard++ < 40) {
                    cur = cur.getParent();
                }
                if (cur != null) return cur;
            }
        }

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

    private void collectTopNodes(
            AccessibilityNodeInfo node,
            int maxBannerY,
            List<String> topTexts,
            List<String> debugNodes,
            int depth
    ) {
        // NOTE: Do NOT filter by node.isVisibleToUser() — on virtual displays it often returns false!
        if (node == null || depth > 40) return;

        Rect r = new Rect();
        node.getBoundsInScreen(r);

        boolean inTopRegion = (maxBannerY == Integer.MAX_VALUE) || (r.top <= maxBannerY && r.bottom > 0);
        if (inTopRegion) {
            String text = node.getText() != null ? node.getText().toString().trim() : "";
            String desc = node.getContentDescription() != null ? node.getContentDescription().toString().trim() : "";
            String viewId = node.getViewIdResourceName() != null ? node.getViewIdResourceName() : "";
            String shortId = viewId.contains("/") ? viewId.substring(viewId.indexOf('/') + 1) : viewId;

            if (!text.isEmpty() && !topTexts.contains(text)) {
                topTexts.add(text);
                if (debugNodes.size() < 25) {
                    debugNodes.add("[" + shortId + "]=\"" + text + "\"");
                }
            } else if (!desc.isEmpty() && !topTexts.contains(desc)) {
                topTexts.add(desc);
                if (debugNodes.size() < 25) {
                    debugNodes.add("[" + shortId + " desc]=\"" + desc + "\"");
                }
            }
        }

        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            collectTopNodes(node.getChild(i), maxBannerY, topTexts, debugNodes, depth + 1);
        }
    }

    private boolean tryParseAndPost(List<String> topTexts, long now) {
        if (topTexts.isEmpty()) return false;

        String distCandidate = null;
        String instructionCandidate = null;
        String roadCandidate = null;

        for (String s : topTexts) {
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

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path (Get-Location) $svcPath), $content, $utf8NoBom)
Write-Host "Updated: $svcPath"
Write-Host "Removed isVisibleToUser() filter that was skipping virtual display nodes."

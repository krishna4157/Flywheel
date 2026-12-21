package io.benwiegand.projection.geargrinder;

import android.accessibilityservice.AccessibilityService;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.util.Log;
import android.util.SparseArray;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import io.benwiegand.projection.geargrinder.channel.NavigationBridge;

public class MapplsNavAccessibilityService extends AccessibilityService {
    private static final String TAG = "MapplsNavReader";
    private static final String MAPPLS_PKG = "com.mmi.maps";

    private static final long POLL_INTERVAL_MS = 2500L;
    private static final long NAV_END_GRACE_MS = 5000L;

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
    private long lastValidNavMs = 0L;
    private boolean mapplsNavActive = false;

    private String lastPostedDist = null;
    private String lastPostedInstr = null;
    private String lastPostedSub = null;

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
        Log.i(TAG, "MapplsNavAccessibilityService connected");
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
        // Background polling handles virtual displays cleanly without blocking UI
    }

    @Override
    public void onInterrupt() {
        Log.i(TAG, "MapplsNavAccessibilityService interrupted");
    }

    private void scanMapplsWindows() {
        long now = System.currentTimeMillis();
        AccessibilityNodeInfo root = findMapplsRoot();
        if (root == null) return;

        try {
            Map<String, String> byId = new HashMap<>();
            int[] visited = new int[]{0};
            collectById(root, byId, visited, 0);

            String distStr = byId.get("navigation_strip_dist");
            String instrStr = byId.get("navigation_strip_text");

            // Active Mappls navigation always has navigation_strip_dist and/or navigation_strip_text
            if ((distStr == null || distStr.isEmpty()) && (instrStr == null || instrStr.isEmpty())) {
                if (mapplsNavActive && (now - lastValidNavMs) > NAV_END_GRACE_MS) {
                    mapplsNavActive = false;
                    lastPostedDist = null;
                    lastPostedInstr = null;
                    lastPostedSub = null;
                    Log.i(TAG, "Mappls navigation ended");
                    NavigationBridge.postEnded();
                }
                return;
            }

            if (distStr == null) distStr = "";
            if (instrStr == null || instrStr.isEmpty()) instrStr = "Continue";

            // Build clean ETA subtext (e.g. "45 min · 11:41 PM")
            String timeToGo = byId.get("time_to_go_text_view");
            String eta = byId.get("eta_text_view");
            String subText = "";
            if (timeToGo != null && !timeToGo.isEmpty() && eta != null && !eta.isEmpty()) {
                subText = timeToGo + " \u00B7 " + eta;
            } else if (eta != null && !eta.isEmpty()) {
                subText = "Arrive " + eta;
            } else if (timeToGo != null && !timeToGo.isEmpty()) {
                subText = timeToGo;
            }

            mapplsNavActive = true;
            lastValidNavMs = now;

            // Skip redundant reposts when nothing changed
            if (Objects.equals(distStr, lastPostedDist)
                    && Objects.equals(instrStr, lastPostedInstr)
                    && Objects.equals(subText, lastPostedSub)) {
                return;
            }
            lastPostedDist = distStr;
            lastPostedInstr = instrStr;
            lastPostedSub = subText;

            // Parse distance & unit
            int distanceMeters = 0;
            String displayDistText = "0";
            int displayUnit = 1; // METERS
            Matcher dm = DISTANCE_PATTERN.matcher(distStr);
            if (dm.find()) {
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
            }

            // Parse maneuver type & turn side from navigation_strip_text
            String lower = instrStr.toLowerCase(Locale.US);
            boolean isLeft = lower.contains("left");
            boolean isRight = lower.contains("right");
            int turnSide = isLeft ? 1 : (isRight ? 2 : 3);
            int turnNumber = 0;

            Matcher em = EXIT_NUM_PATTERN.matcher(lower);
            if (em.find()) {
                try { turnNumber = Integer.parseInt(em.group(1)); } catch (NumberFormatException ignored) {}
            }

            int maneuverType;
            // if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("u turn")) {
            //     maneuverType = isLeft ? 11 : 12; turnSide = isLeft ? 1 : 2; // India LHT default: U_TURN_RIGHT (12)
            // }
            if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("u turn") || lower.contains("make a u")) {
                if (isLeft && !isRight) {
                    maneuverType = 11; // U_TURN_LEFT (⮏, right-to-left)
                    turnSide = 1;      // LEFT
                } else {
                    maneuverType = 12; // U_TURN_RIGHT (⮎, left-to-right — India LHT default)
                    turnSide = 2;      // RIGHT
                }
            } 
            else if (lower.contains("roundabout")) {
                maneuverType = 32;
            } else if (lower.contains("sharp")) {
                maneuverType = isLeft ? 9 : 10;
            } else if (lower.contains("slight") || lower.contains("bear")) {
                maneuverType = isLeft ? 5 : 6;
            } else if (lower.contains("off-ramp") || lower.contains("take the exit") || lower.contains("exit")) {
                maneuverType = isRight ? 24 : 23; turnSide = isRight ? 2 : 1; // India LHT default: OFF_RAMP_NORMAL_LEFT (23)
            } else if (lower.contains("on-ramp") || lower.contains("ramp")) {
                maneuverType = isRight ? 16 : 15; turnSide = isRight ? 2 : 1; // India LHT default: ON_RAMP_NORMAL_LEFT (15)
            } else if (lower.contains("merge")) {
                maneuverType = isLeft ? 27 : (isRight ? 28 : 29);
            } else if (lower.contains("fork")) {
                maneuverType = isRight ? 26 : 25; turnSide = isRight ? 2 : 1; // India LHT default: FORK_LEFT (25)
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

            String roadName = instrStr.replaceAll("(?i)^\\s*(?:towards?|onto)\\s+", "").trim();
            if (roadName.length() > 64) roadName = roadName.substring(0, 64);

            Log.i(TAG, "Mappls nav -> dist=\"" + distStr + "\" instr=\"" + instrStr
                    + "\" sub=\"" + subText + "\" maneuver=" + maneuverType + " side=" + turnSide);

            NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                    roadName, instrStr, subText, maneuverType, turnSide, turnNumber,
                    distanceMeters, displayDistText, displayUnit
            ));
        } catch (Throwable t) {
            Log.w(TAG, "Error scanning Mappls UI: " + t.getMessage());
        } finally {
            root.recycle();
        }
    }

    private AccessibilityNodeInfo findMapplsRoot() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            SparseArray<List<AccessibilityWindowInfo>> all = getWindowsOnAllDisplays();
            if (all != null) {
                for (int i = 0; i < all.size(); i++) {
                    List<AccessibilityWindowInfo> windows = all.valueAt(i);
                    if (windows == null) continue;
                    for (AccessibilityWindowInfo w : windows) {
                        AccessibilityNodeInfo root = w.getRoot();
                        if (root != null) {
                            if (MAPPLS_PKG.equals(String.valueOf(root.getPackageName()))) {
                                return root;
                            }
                            root.recycle();
                        }
                    }
                }
            }
        }
        AccessibilityNodeInfo active = getRootInActiveWindow();
        if (active != null) {
            if (MAPPLS_PKG.equals(String.valueOf(active.getPackageName()))) {
                return active;
            }
            active.recycle();
        }
        return null;
    }

    private void collectById(
            AccessibilityNodeInfo node,
            Map<String, String> out,
            int[] visited,
            int depth
    ) {
        if (node == null || depth > 40 || visited[0] > 400) return;
        visited[0]++;

        String viewId = node.getViewIdResourceName();
        if (viewId != null) {
            String shortId = viewId.contains("/") ? viewId.substring(viewId.indexOf('/') + 1) : viewId;
            if ("navigation_strip_dist".equals(shortId)
                    || "navigation_strip_text".equals(shortId)
                    || "time_to_go_text_view".equals(shortId)
                    || "eta_text_view".equals(shortId)) {
                CharSequence cs = node.getText();
                if (cs != null) {
                    String val = cs.toString().trim();
                    if (!val.isEmpty()) {
                        out.put(shortId, val);
                    }
                }
            }
        }

        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child != null) {
                collectById(child, out, visited, depth + 1);
                child.recycle();
            }
        }
    }
}
package io.benwiegand.projection.geargrinder;

import android.app.Notification;
import android.content.ComponentName;
import android.content.Intent;
import android.os.Binder;
import android.os.Bundle;
import android.os.IBinder;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.util.Log;

import java.util.LinkedList;
import java.util.Locale;
import java.util.Queue;
import java.util.Set;
import java.util.function.Consumer;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import io.benwiegand.projection.geargrinder.callback.MakeshiftBindCallback;
import io.benwiegand.projection.geargrinder.channel.NavigationBridge;
import io.benwiegand.projection.geargrinder.makeshiftbind.MakeshiftBind;

public class NotificationService extends NotificationListenerService implements MakeshiftBindCallback {
    private static final String TAG = NotificationService.class.getSimpleName();

    private static final Set<String> NAV_PACKAGES = Set.of(
            "com.google.android.apps.maps",
            "com.waze",
            "com.mmi.maps",
            "app.organicmaps.web"
    );

    private static final Pattern DISTANCE_PATTERN = Pattern.compile(
            "(\\d+(?:[.,]\\d+)?)[\\s\\u00A0]*(km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\b",
            Pattern.CASE_INSENSITIVE
    );

    private static final Pattern LEADING_DIST_STRIP = Pattern.compile(
            "^\\s*\\d+(?:[.,]\\d+)?[\\s\\u00A0]*(?:km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\s*[Â·â€¢\\-â€“â€”:]?\\s*",
            Pattern.CASE_INSENSITIVE
    );

    private static final Pattern EXIT_NUM_PATTERN = Pattern.compile(
            "\\b(\\d+)(?:st|nd|rd|th)\\s+exit\\b",
            Pattern.CASE_INSENSITIVE
    );

    private final ServiceBinder binder = new ServiceBinder();
    private MakeshiftBind makeshiftBind = null;
    private String activeNavPackage = null;

    private final Queue<NotificationListener> listeners = new LinkedList<>();

    public interface NotificationListener {
        void onNotificationPosted(StatusBarNotification sbn);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        Log.v(TAG, "notification listener created");
        makeshiftBind = new MakeshiftBind(this, new ComponentName(this, NotificationService.class), this);
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        Log.v(TAG, "notification listener destroyed");
        makeshiftBind.destroy();
    }

    @Override
    public IBinder onMakeshiftBind(Intent intent) {
        return binder;
    }

    private void callListeners(Consumer<NotificationListener> consumer) {
        for (NotificationListener listener : listeners) {
            try {
                consumer.accept(listener);
            } catch (Throwable t) {
                Log.e(TAG, "exception thrown while calling listener", t);
                assert false;
            }
        }
    }

    @Override
    public void onListenerConnected() {
        Log.v(TAG, "notification listener connected");
    }

    @Override
    public void onListenerDisconnected() {
        Log.v(TAG, "notification listener disconnected");
    }

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        Log.d(TAG, "notification posted");
        if (sbn != null && NAV_PACKAGES.contains(sbn.getPackageName())) {
            handleNavigationNotification(sbn);
        }
        callListeners(l -> l.onNotificationPosted(sbn));
    }

    @Override
    public void onNotificationRemoved(StatusBarNotification sbn) {
        if (sbn != null && sbn.getPackageName().equals(activeNavPackage) && sbn.isOngoing()) {
            Log.i(TAG, "navigation notification removed for " + activeNavPackage);
            activeNavPackage = null;
            NavigationBridge.postEnded();
        }
    }

    private void handleNavigationNotification(StatusBarNotification sbn) {
        Notification notification = sbn.getNotification();
        if (notification == null || !sbn.isOngoing()) return;

        Bundle extras = notification.extras;
        if (extras == null) return;

        String title = charSeqToString(extras.getCharSequence(Notification.EXTRA_TITLE));
        String text = charSeqToString(extras.getCharSequence(Notification.EXTRA_TEXT));
        String subText = charSeqToString(extras.getCharSequence(Notification.EXTRA_SUB_TEXT));
        String bigText = charSeqToString(extras.getCharSequence(Notification.EXTRA_BIG_TEXT));

        String rawCombined = (title + " " + text + " " + bigText).trim();
        if (rawCombined.isEmpty()) return;

        Log.d(TAG, "nav notification [" + sbn.getPackageName() + "]: title=\"" + title
                + "\" text=\"" + text + "\" sub=\"" + subText + "\"");

        // Skip transient "Starting navigation..." placeholder
        if (title.toLowerCase(Locale.US).startsWith("starting navigation")) return;

        // Parse distance & unit
        int distanceMeters = 0;
        String displayDistText = "0";
        int displayUnit = 1; // METERS
        Matcher dm = DISTANCE_PATTERN.matcher(title + " " + text);
        if (dm.find()) {
            try {
                String numStr = dm.group(1).replace(',', '.');
                double val = Double.parseDouble(numStr);
                String unit = dm.group(2).toLowerCase(Locale.US);
                displayDistText = numStr;
                if (unit.startsWith("km") || unit.startsWith("kilometer")) {
                    distanceMeters = (int) Math.round(val * 1000.0);
                    displayUnit = (val < 10.0) ? 3 : 2; // KILOMETERS_P1 or KILOMETERS
                } else if (unit.startsWith("mi")) {
                    distanceMeters = (int) Math.round(val * 1609.34);
                    displayUnit = (val < 10.0) ? 5 : 4; // MILES_P1 or MILES
                } else if (unit.startsWith("ft") || unit.startsWith("feet")) {
                    distanceMeters = (int) Math.round(val * 0.3048);
                    displayUnit = 6; // FEET
                } else if (unit.startsWith("yd") || unit.startsWith("yard")) {
                    distanceMeters = (int) Math.round(val * 0.9144);
                    displayUnit = 7; // YARDS
                } else {
                    distanceMeters = (int) Math.round(val);
                    displayUnit = 1; // METERS
                }
            } catch (NumberFormatException ignored) {}
        }

        // Map to exact AAP ManeuverType.Enum (0..50) + TurnSide (1=LEFT, 2=RIGHT, 3=UNSPECIFIED)
        String lower = rawCombined.toLowerCase(Locale.US);
        boolean isLeft = lower.contains("left");
        boolean isRight = lower.contains("right");
        int turnSide = isLeft ? 1 : (isRight ? 2 : 3);
        int turnNumber = 0;

        Matcher em = EXIT_NUM_PATTERN.matcher(lower);
        if (em.find()) {
            try { turnNumber = Integer.parseInt(em.group(1)); } catch (NumberFormatException ignored) {}
        }

        int maneuverType;
        // if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("make a u")) {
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
            maneuverType = 32; // ROUNDABOUT_ENTER_AND_EXIT_CW
        } else if (lower.contains("sharp")) {
            maneuverType = isLeft ? 9 : 10; // TURN_SHARP_LEFT (9) / TURN_SHARP_RIGHT (10)
        } else if (lower.contains("slight") || lower.contains("bear")) {
            maneuverType = isLeft ? 5 : 6; // TURN_SLIGHT_LEFT (5) / TURN_SLIGHT_RIGHT (6)
        } else if (lower.contains("off-ramp") || lower.contains("take the exit") || lower.contains("exit")) {
            maneuverType = isRight ? 24 : 23; turnSide = isRight ? 2 : 1; // India LHT default: OFF_RAMP_NORMAL_LEFT (23)
        } else if (lower.contains("on-ramp") || lower.contains("ramp")) {
            maneuverType = isRight ? 16 : 15; turnSide = isRight ? 2 : 1; // India LHT default: ON_RAMP_NORMAL_LEFT (15)
        } else if (lower.contains("merge")) {
            maneuverType = isLeft ? 27 : (isRight ? 28 : 29); // MERGE_LEFT/RIGHT/UNSPECIFIED
        } else if (lower.contains("fork")) {
            maneuverType = isRight ? 26 : 25; turnSide = isRight ? 2 : 1; // India LHT default: FORK_LEFT (25)
        } else if (lower.contains("keep left")) {
            maneuverType = 3; // KEEP_LEFT
        } else if (lower.contains("keep right")) {
            maneuverType = 4; // KEEP_RIGHT
        } else if (lower.contains("destination") || lower.contains("arrive") || lower.contains("arrived")) {
            maneuverType = isLeft ? 41 : (isRight ? 42 : 39); // DESTINATION / LEFT / RIGHT
        } else if (isLeft) {
            maneuverType = 7; // TURN_NORMAL_LEFT
        } else if (isRight) {
            maneuverType = 8; // TURN_NORMAL_RIGHT
        } else if (lower.contains("head ") || lower.contains("depart")) {
            maneuverType = 1; // DEPART (straight arrow)
        } else {
            maneuverType = 36; // STRAIGHT
        }

        // Clean instruction & road name (strip leading "80 m Â· ")
        String cleanedTitle = LEADING_DIST_STRIP.matcher(title).replaceFirst("").trim();
        String instructionText = !cleanedTitle.isEmpty() ? cleanedTitle : title;
        String roadName = !text.isEmpty() ? text : instructionText;
        roadName = roadName.replaceAll("(?i)^\\s*towards?\\s+", "").trim();
        if (roadName.length() > 64) roadName = roadName.substring(0, 64);

        activeNavPackage = sbn.getPackageName();
        NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                roadName, instructionText, subText, maneuverType, turnSide, turnNumber,
                distanceMeters, displayDistText, displayUnit
        ));
    }

    private static String charSeqToString(CharSequence cs) {
        return cs != null ? cs.toString().trim() : "";
    }

    public class ServiceBinder extends Binder {
        public void registerListener(NotificationListener listener) {
            listeners.add(listener);
        }

        public void unregisterCallback(NotificationListener listener) {
            listeners.remove(listener);
        }
    }
}
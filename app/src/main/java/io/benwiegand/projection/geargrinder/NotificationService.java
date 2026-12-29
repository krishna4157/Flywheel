package io.benwiegand.projection.geargrinder;

import android.app.Notification;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.Icon;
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
            "^\\s*\\d+(?:[.,]\\d+)?[\\s\\u00A0]*(?:km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\s*[\\u00B7\\u2022\\-\\u2013\\u2014:]?\\s*",
            Pattern.CASE_INSENSITIVE
    );

    private static final Pattern EXIT_NUM_PATTERN = Pattern.compile(
            "\\b(\\d+)(?:st|nd|rd|th)\\s+exit\\b",
            Pattern.CASE_INSENSITIVE
    );

    private static final Pattern WORD_LEFT = Pattern.compile("\\bleft\\b");
    private static final Pattern WORD_RIGHT = Pattern.compile("\\bright\\b");
    private static final Pattern WORD_ROUNDABOUT = Pattern.compile(
            "\\b(roundabout|traffic\\s+circle|circle|cir|rotary|chowk)\\b"
    );
    private static final Pattern WORD_UTURN = Pattern.compile(
            "\\b(u-?turn|make\\s+a\\s+u)\\b"
    );
    private static final Pattern WORD_SHARP = Pattern.compile("\\bsharp\\b");
    private static final Pattern WORD_SLIGHT = Pattern.compile("\\b(slight|slightly|bear)\\b");
    private static final Pattern WORD_OFF_RAMP = Pattern.compile("\\b(off-?ramp|take\\s+the\\s+exit|exit)\\b");
    private static final Pattern WORD_ON_RAMP = Pattern.compile("\\b(on-?ramp|ramp)\\b");
    private static final Pattern WORD_MERGE = Pattern.compile("\\bmerge\\b");
    private static final Pattern WORD_FORK = Pattern.compile("\\bfork\\b");
    private static final Pattern WORD_KEEP_LEFT = Pattern.compile("\\bkeep\\s+left\\b");
    private static final Pattern WORD_KEEP_RIGHT = Pattern.compile("\\bkeep\\s+right\\b");
    private static final Pattern WORD_DEST = Pattern.compile("\\b(destination|arrive|arrived)\\b");
    private static final Pattern WORD_HEAD = Pattern.compile("\\b(head|depart)\\b");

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

        // Clean instruction & road name (strip leading "80 m · ")
        String cleanedTitle = LEADING_DIST_STRIP.matcher(title).replaceFirst("").trim();
        String instructionText = !cleanedTitle.isEmpty() ? cleanedTitle : title;
        String roadName = !text.isEmpty() ? text : instructionText;
        roadName = roadName.replaceAll("(?i)^\\s*towards?\\s+", "").trim();
        if (roadName.length() > 64) roadName = roadName.substring(0, 64);

        // Parse primary instruction first so street names don't hijack the maneuver symbol
        String primary = (!cleanedTitle.isEmpty() ? cleanedTitle : text).toLowerCase(Locale.US);
        String fullLower = rawCombined.toLowerCase(Locale.US);

        int turnNumber = 0;
        Matcher em = EXIT_NUM_PATTERN.matcher(fullLower);
        if (em.find()) {
            try { turnNumber = Integer.parseInt(em.group(1)); } catch (NumberFormatException ignored) {}
        }

        String parseTarget = primary;
        boolean hasVerb = WORD_UTURN.matcher(parseTarget).find()
                || WORD_ROUNDABOUT.matcher(parseTarget).find()
                || WORD_SHARP.matcher(parseTarget).find()
                || WORD_SLIGHT.matcher(parseTarget).find()
                || WORD_OFF_RAMP.matcher(parseTarget).find()
                || WORD_ON_RAMP.matcher(parseTarget).find()
                || WORD_MERGE.matcher(parseTarget).find()
                || WORD_FORK.matcher(parseTarget).find()
                || WORD_KEEP_LEFT.matcher(parseTarget).find()
                || WORD_KEEP_RIGHT.matcher(parseTarget).find()
                || WORD_DEST.matcher(parseTarget).find()
                || WORD_LEFT.matcher(parseTarget).find()
                || WORD_RIGHT.matcher(parseTarget).find()
                || WORD_HEAD.matcher(parseTarget).find();
        if (!hasVerb && !text.isEmpty()) {
            parseTarget = text.toLowerCase(Locale.US);
        }

        boolean isLeft = WORD_LEFT.matcher(parseTarget).find();
        boolean isRight = WORD_RIGHT.matcher(parseTarget).find();
        int turnSide = isLeft ? 1 : (isRight ? 2 : 3); // 1=LEFT, 2=RIGHT, 3=UNSPECIFIED

        int maneuverType;
        if (WORD_UTURN.matcher(parseTarget).find()) {
            if (isLeft && !isRight) {
                maneuverType = 11; // U_TURN_LEFT
                turnSide = 1;
            } else {
                maneuverType = 12; // U_TURN_RIGHT (India LHT default)
                turnSide = 2;
            }
        } else if (turnNumber > 0 || WORD_ROUNDABOUT.matcher(parseTarget).find()
                || WORD_ROUNDABOUT.matcher(fullLower).find()) {
            maneuverType = 32; // ROUNDABOUT_ENTER_AND_EXIT_CW (India LHT)
            if (turnNumber == 1) {
                turnSide = 1; // 1st exit = left
            } else if (turnNumber == 2) {
                turnSide = 3; // 2nd exit = straight
            } else if (turnNumber >= 3) {
                turnSide = 2; // 3rd/4th+ exit = right / U-turn
            } else {
                turnSide = 3;
            }
        } else if (WORD_KEEP_LEFT.matcher(parseTarget).find()) {
            maneuverType = 3; // KEEP_LEFT
            turnSide = 1;
        } else if (WORD_KEEP_RIGHT.matcher(parseTarget).find()) {
            maneuverType = 4; // KEEP_RIGHT
            turnSide = 2;
        } else if (WORD_SHARP.matcher(parseTarget).find()) {
            maneuverType = isLeft ? 9 : 10; // TURN_SHARP_LEFT / RIGHT
        } else if (WORD_SLIGHT.matcher(parseTarget).find()) {
            maneuverType = isLeft ? 5 : 6; // TURN_SLIGHT_LEFT / RIGHT
        } else if (WORD_OFF_RAMP.matcher(parseTarget).find()) {
            maneuverType = isRight ? 24 : 23; // India LHT default: OFF_RAMP_NORMAL_LEFT
            turnSide = isRight ? 2 : 1;
        } else if (WORD_ON_RAMP.matcher(parseTarget).find()) {
            maneuverType = isRight ? 16 : 15; // India LHT default: ON_RAMP_NORMAL_LEFT
            turnSide = isRight ? 2 : 1;
        } else if (WORD_MERGE.matcher(parseTarget).find()) {
            maneuverType = isLeft ? 27 : (isRight ? 28 : 29);
        } else if (WORD_FORK.matcher(parseTarget).find()) {
            maneuverType = isRight ? 26 : 25; // India LHT default: FORK_LEFT
            turnSide = isRight ? 2 : 1;
        } else if (WORD_DEST.matcher(parseTarget).find()) {
            maneuverType = isLeft ? 41 : (isRight ? 42 : 39);
        } else if (isLeft && !isRight) {
            maneuverType = 7; // TURN_NORMAL_LEFT
            turnSide = 1;
        } else if (isRight && !isLeft) {
            maneuverType = 8; // TURN_NORMAL_RIGHT
            turnSide = 2;
        } else if (WORD_HEAD.matcher(parseTarget).find()) {
            maneuverType = 1; // DEPART
            turnSide = 3;
        } else {
            maneuverType = 36; // STRAIGHT
            turnSide = 3;
        }

        Bitmap turnIcon = extractTurnIcon(notification);

        activeNavPackage = sbn.getPackageName();
        NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                roadName, instructionText, subText, maneuverType, turnSide, turnNumber,
                distanceMeters, displayDistText, displayUnit, turnIcon
        ));
    }

    private Bitmap extractTurnIcon(Notification notification) {
        try {
            Icon largeIcon = notification.getLargeIcon();
            if (largeIcon == null) return null;
            Drawable d = largeIcon.loadDrawable(this);
            if (d == null) return null;
            if (d instanceof BitmapDrawable bd && bd.getBitmap() != null) {
                return bd.getBitmap();
            }
            int w = Math.max(1, Math.min(128, d.getIntrinsicWidth() > 0 ? d.getIntrinsicWidth() : 96));
            int h = Math.max(1, Math.min(128, d.getIntrinsicHeight() > 0 ? d.getIntrinsicHeight() : 96));
            Bitmap bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            Canvas canvas = new Canvas(bmp);
            d.setBounds(0, 0, w, h);
            d.draw(canvas);
            return bmp;
        } catch (Throwable t) {
            Log.w(TAG, "Failed to extract nav notification largeIcon", t);
            return null;
        }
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

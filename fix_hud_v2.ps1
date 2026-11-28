$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/java/io/benwiegand/projection/geargrinder")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Update NavigationBridge.java (adds displayDistanceText + ManeuverType 0..50)
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/channel/NavigationBridge.java" @'
package io.benwiegand.projection.geargrinder.channel;

public final class NavigationBridge {
    public record NavUpdate(
            String roadName,
            String instructionText,
            int maneuverType,
            int turnSide,
            int turnNumber,
            int distanceMeters,
            String displayDistanceText,
            int displayDistanceUnit
    ) {}

    public interface Listener {
        void onNavigationUpdate(NavUpdate update);
        void onNavigationEnded();
    }

    private static volatile Listener activeListener = null;
    private static volatile NavUpdate lastUpdate = null;

    private NavigationBridge() {}

    public static void setListener(Listener listener) {
        activeListener = listener;
        NavUpdate pending = lastUpdate;
        if (listener != null && pending != null) {
            listener.onNavigationUpdate(pending);
        }
    }

    public static void clearListener(Listener listener) {
        if (activeListener == listener) {
            activeListener = null;
        }
    }

    public static void postUpdate(NavUpdate update) {
        lastUpdate = update;
        Listener listener = activeListener;
        if (listener != null) {
            listener.onNavigationUpdate(update);
        }
    }

    public static void postEnded() {
        lastUpdate = null;
        Listener listener = activeListener;
        if (listener != null) {
            listener.onNavigationEnded();
        }
    }
}
'@

# ==============================================================================
# 2. Update NavigationStatusChannel.java
#    - Stops sending deprecated 0x8005 (which VF7 rejected with 0x00FF)
#    - Sends modern 0x8006 (NavigationNotification) + 0x8007 (NavigationNextTurnDistanceEvent)
#      AND fixed 0x8004 (NavigationTurnEvent with ManeuverType, TurnSide, distance_meters, unit)
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/channel/NavigationStatusChannel.java" @'
package io.benwiegand.projection.geargrinder.channel;

import static io.benwiegand.projection.geargrinder.message.AAFrame.COMMAND_ID_LENGTH;
import static io.benwiegand.projection.geargrinder.protocol.AAConstants.CMD_CHANNEL_OPEN_REQUEST;
import static io.benwiegand.projection.geargrinder.protocol.AAConstants.CMD_CHANNEL_OPEN_RESPONSE;
import static io.benwiegand.projection.geargrinder.util.ByteUtil.hexDump;
import static io.benwiegand.projection.geargrinder.util.ByteUtil.readUInt16;

import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Objects;
import java.util.function.IntConsumer;

import io.benwiegand.projection.geargrinder.callback.MessageListener;
import io.benwiegand.projection.geargrinder.message.MessageBroker;
import io.benwiegand.projection.geargrinder.proto.data.readable.ChannelOpenResponse;
import io.benwiegand.projection.geargrinder.proto.data.readable.nav.NavigationChannelMeta;
import io.benwiegand.projection.geargrinder.proto.data.writable.ChannelOpenRequest;

public class NavigationStatusChannel implements MessageListener, NavigationBridge.Listener {
    private static final String TAG = NavigationStatusChannel.class.getSimpleName();

    // AAP NavigationStatusChannel message IDs (receiverLib 4.1)
    private static final int NAV_CMD_INSTRUMENT_CLUSTER_START = 0x8001;
    private static final int NAV_CMD_INSTRUMENT_CLUSTER_STOP  = 0x8002;
    private static final int NAV_CMD_STATUS                   = 0x8003;
    private static final int NAV_CMD_TURN_EVENT               = 0x8004;
    private static final int NAV_CMD_NOTIFICATION             = 0x8006;
    private static final int NAV_CMD_NEXT_TURN_DISTANCE_EVENT = 0x8007;

    private static final int NAV_STATUS_ACTIVE   = 1;
    private static final int NAV_STATUS_INACTIVE = 2;

    private static final int NAV_FOCUS_NATIVE    = 1;
    private static final int NAV_FOCUS_PROJECTED = 2;

    private final MessageBroker mb;
    private final NavigationChannelMeta channelMeta;
    private final IntConsumer navFocusRequester;
    private final MessageBroker.MessageSendParameters controlMessageParams;
    private final MessageBroker.MessageSendParameters messageParams;

    private volatile boolean channelOpen = false;
    private volatile boolean navActive = false;
    private long lastUpdateSentMs = 0L;
    private String lastRoadSent = null;
    private int lastManeuverSent = -1;
    private int lastDistanceSent = -1;

    public NavigationStatusChannel(MessageBroker mb, NavigationChannelMeta channelMeta, IntConsumer navFocusRequester) {
        this.mb = mb;
        this.channelMeta = channelMeta;
        this.navFocusRequester = navFocusRequester;
        this.controlMessageParams = new MessageBroker.MessageSendParameters(channelMeta.channelId(), true, true);
        this.messageParams = new MessageBroker.MessageSendParameters(channelMeta.channelId(), true, false);

        mb.registerForChannel(channelMeta.channelId(), this);
        NavigationBridge.setListener(this);
    }

    public void destroy() {
        NavigationBridge.clearListener(this);
        if (channelOpen && navActive && mb.isAlive()) {
            sendNavigationStatus(NAV_STATUS_INACTIVE);
        }
        channelOpen = false;
        navActive = false;
    }

    public void openChannel() {
        Log.i(TAG, "sending navigation channel open request (ch=" + channelMeta.channelId()
                + ", minInterval=" + channelMeta.minimumIntervalMs()
                + "ms, type=" + channelMeta.instrumentClusterType() + ")");
        mb.sendMessage(controlMessageParams, CMD_CHANNEL_OPEN_REQUEST,
                new ChannelOpenRequest(0, channelMeta.channelId()).serialize());
    }

    @Override
    public void onMessage(int channelId, int flags, byte[] buffer, int payloadOffset, int payloadLength) {
        if (payloadLength < COMMAND_ID_LENGTH) return;
        int command = readUInt16(buffer, payloadOffset);
        switch (command) {
            case CMD_CHANNEL_OPEN_RESPONSE -> {
                ChannelOpenResponse response = ChannelOpenResponse.parse(
                        buffer, payloadOffset + COMMAND_ID_LENGTH, payloadLength - COMMAND_ID_LENGTH);
                Log.i(TAG, "navigation channel open response: " + response);
                if (response != null && response.status() != ChannelOpenResponse.Status.ERROR) {
                    channelOpen = true;
                }
            }
            case NAV_CMD_INSTRUMENT_CLUSTER_START -> {
                Log.i(TAG, "headunit sent InstrumentClusterStart");
                channelOpen = true;
            }
            case NAV_CMD_INSTRUMENT_CLUSTER_STOP -> {
                Log.i(TAG, "headunit sent InstrumentClusterStop");
            }
            default -> {
                Log.d(TAG, "unhandled nav channel command: 0x" + Integer.toHexString(command)
                        + " payload=" + hexDump(buffer, payloadOffset, payloadLength));
            }
        }
    }

    @Override
    public synchronized void onNavigationUpdate(NavigationBridge.NavUpdate update) {
        if (!channelOpen || !mb.isAlive() || update == null) return;

        if (!navActive) {
            navActive = true;
            if (navFocusRequester != null) {
                navFocusRequester.accept(NAV_FOCUS_PROJECTED);
            }
            sendNavigationStatus(NAV_STATUS_ACTIVE);
        }

        boolean turnChanged = !Objects.equals(update.roadName(), lastRoadSent)
                || update.maneuverType() != lastManeuverSent;
        boolean distChanged = update.distanceMeters() != lastDistanceSent;

        long now = System.currentTimeMillis();
        long minInterval = Math.max(1000, channelMeta.minimumIntervalMs());
        if (!turnChanged && (!distChanged || (now - lastUpdateSentMs) < minInterval)) {
            return;
        }

        // 1. Send modern 0x8006 NavigationNotification (steps -> maneuver + cue + road)
        if (turnChanged) {
            sendNavigationNotification(update);
        }

        // 2. Send modern 0x8007 NavigationNextTurnDistanceEvent (step_distance + current_road)
        if (update.distanceMeters() >= 0) {
            sendNavigationDistanceEvent(update);
        }

        // 3. Also send corrected 0x8004 NavigationTurnEvent (road, maneuver_type, turn_direction, distance_meters, unit)
        sendTurnEvent(update);

        lastRoadSent = update.roadName();
        lastManeuverSent = update.maneuverType();
        lastDistanceSent = update.distanceMeters();
        lastUpdateSentMs = now;
    }

    @Override
    public synchronized void onNavigationEnded() {
        if (!channelOpen || !mb.isAlive() || !navActive) return;
        navActive = false;
        lastRoadSent = null;
        lastManeuverSent = -1;
        lastDistanceSent = -1;
        sendNavigationStatus(NAV_STATUS_INACTIVE);
        if (navFocusRequester != null) {
            navFocusRequester.accept(NAV_FOCUS_NATIVE);
        }
    }

    private void sendNavigationStatus(int status) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        writeVarintField(out, 1, status);
        Log.d(TAG, "sending NavigationStatus=" + status);
        mb.sendMessage(messageParams, NAV_CMD_STATUS, out.toByteArray());
    }

    // 0x8006 NavigationNotification { repeated NavigationStep steps = 1; }
    private void sendNavigationNotification(NavigationBridge.NavUpdate u) {
        // NavigationManeuver { type = 1; roundabout_exit_number = 2; }
        ByteArrayOutputStream maneuver = new ByteArrayOutputStream();
        writeVarintField(maneuver, 1, u.maneuverType());
        if (u.turnNumber() > 0) {
            writeVarintField(maneuver, 2, u.turnNumber());
        }

        // NavigationText { text = 1; }
        ByteArrayOutputStream instruction = new ByteArrayOutputStream();
        String cue = (u.instructionText() != null && !u.instructionText().isEmpty())
                ? u.instructionText()
                : u.roadName();
        if (cue != null && !cue.isEmpty()) {
            writeStringField(instruction, 1, cue);
        }

        // NavigationRoadInfo { repeated string road_names = 1; }
        ByteArrayOutputStream roadInfo = new ByteArrayOutputStream();
        if (u.roadName() != null && !u.roadName().isEmpty()) {
            writeStringField(roadInfo, 1, u.roadName());
        }

        // NavigationStep { maneuver = 1; instruction = 2; road_info = 4; }
        ByteArrayOutputStream step = new ByteArrayOutputStream();
        writeBytesField(step, 1, maneuver.toByteArray());
        if (instruction.size() > 0) {
            writeBytesField(step, 2, instruction.toByteArray());
        }
        if (roadInfo.size() > 0) {
            writeBytesField(step, 4, roadInfo.toByteArray());
        }

        ByteArrayOutputStream notif = new ByteArrayOutputStream();
        writeBytesField(notif, 1, step.toByteArray());

        Log.d(TAG, "sending NavigationNotification(0x8006) maneuver=" + u.maneuverType()
                + " cue=\"" + cue + "\" road=\"" + u.roadName() + "\"");
        mb.sendMessage(messageParams, NAV_CMD_NOTIFICATION, notif.toByteArray());
    }

    // 0x8007 NavigationNextTurnDistanceEvent { step_distance = 1; current_road = 3; }
    private void sendNavigationDistanceEvent(NavigationBridge.NavUpdate u) {
        // NavigationDistance { meters = 1; display_value = 2; display_units = 3; }
        ByteArrayOutputStream dist = new ByteArrayOutputStream();
        writeVarintField(dist, 1, u.distanceMeters());
        if (u.displayDistanceText() != null && !u.displayDistanceText().isEmpty()) {
            writeStringField(dist, 2, u.displayDistanceText());
        }
        if (u.displayDistanceUnit() > 0) {
            writeVarintField(dist, 3, u.displayDistanceUnit());
        }

        // NavigationStepDistance { distance = 1; }
        ByteArrayOutputStream stepDist = new ByteArrayOutputStream();
        writeBytesField(stepDist, 1, dist.toByteArray());

        ByteArrayOutputStream msg = new ByteArrayOutputStream();
        writeBytesField(msg, 1, stepDist.toByteArray());
        if (u.roadName() != null && !u.roadName().isEmpty()) {
            ByteArrayOutputStream roadText = new ByteArrayOutputStream();
            writeStringField(roadText, 1, u.roadName());
            writeBytesField(msg, 3, roadText.toByteArray());
        }

        Log.d(TAG, "sending NavigationNextTurnDistanceEvent(0x8007) dist=" + u.distanceMeters()
                + "m text=\"" + u.displayDistanceText() + "\" unit=" + u.displayDistanceUnit());
        mb.sendMessage(messageParams, NAV_CMD_NEXT_TURN_DISTANCE_EVENT, msg.toByteArray());
    }

    // 0x8004 NavigationTurnEvent { road_name=1; maneuver_type=2; turn_direction=3; distance_meters=5; distance_unit=6; }
    private void sendTurnEvent(NavigationBridge.NavUpdate u) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        if (u.roadName() != null && !u.roadName().isEmpty()) {
            writeStringField(out, 1, u.roadName());
        }
        writeVarintField(out, 2, u.maneuverType());
        if (u.turnSide() > 0) {
            writeVarintField(out, 3, u.turnSide());
        }
        if (u.distanceMeters() >= 0) {
            writeVarintField(out, 5, u.distanceMeters());
            writeVarintField(out, 6, u.displayDistanceUnit());
        }
        Log.d(TAG, "sending NavigationTurnEvent(0x8004) road=\"" + u.roadName()
                + "\" maneuver=" + u.maneuverType() + " side=" + u.turnSide()
                + " dist=" + u.distanceMeters() + " unit=" + u.displayDistanceUnit());
        mb.sendMessage(messageParams, NAV_CMD_TURN_EVENT, out.toByteArray());
    }

    private static void writeVarintField(ByteArrayOutputStream out, int fieldNumber, long value) {
        writeRawVarint(out, ((long) fieldNumber << 3));
        writeRawVarint(out, value);
    }

    private static void writeStringField(ByteArrayOutputStream out, int fieldNumber, String value) {
        writeBytesField(out, fieldNumber, value.getBytes(StandardCharsets.UTF_8));
    }

    private static void writeBytesField(ByteArrayOutputStream out, int fieldNumber, byte[] bytes) {
        writeRawVarint(out, ((long) fieldNumber << 3) | 2L);
        writeRawVarint(out, bytes.length);
        out.write(bytes, 0, bytes.length);
    }

    private static void writeRawVarint(ByteArrayOutputStream out, long value) {
        long v = value;
        while ((v & ~0x7FL) != 0) {
            out.write((int) ((v & 0x7FL) | 0x80L));
            v >>>= 7;
        }
        out.write((int) v);
    }
}
'@

# ==============================================================================
# 3. Update NotificationService.java
#    - Maps Google Maps notifications cleanly to AAP ManeuverType.Enum (0..50)
#    - Strips leading "80 m · " (including NBSP \u00A0) from instruction/road text
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/NotificationService.java" @'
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
            "^\\s*\\d+(?:[.,]\\d+)?[\\s\\u00A0]*(?:km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\s*[·•\\-–—:]?\\s*",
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
        if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("make a u")) {
            maneuverType = isRight ? 12 : 11; // U_TURN_RIGHT (12) / U_TURN_LEFT (11)
        } else if (lower.contains("roundabout")) {
            maneuverType = 32; // ROUNDABOUT_ENTER_AND_EXIT_CW
        } else if (lower.contains("sharp")) {
            maneuverType = isLeft ? 9 : 10; // TURN_SHARP_LEFT (9) / TURN_SHARP_RIGHT (10)
        } else if (lower.contains("slight") || lower.contains("bear")) {
            maneuverType = isLeft ? 5 : 6; // TURN_SLIGHT_LEFT (5) / TURN_SLIGHT_RIGHT (6)
        } else if (lower.contains("off-ramp") || lower.contains("take the exit") || lower.contains("exit")) {
            maneuverType = isLeft ? 23 : 24; // OFF_RAMP_NORMAL_LEFT (23) / RIGHT (24)
        } else if (lower.contains("on-ramp") || lower.contains("ramp")) {
            maneuverType = isLeft ? 15 : 16; // ON_RAMP_NORMAL_LEFT (15) / RIGHT (16)
        } else if (lower.contains("merge")) {
            maneuverType = isLeft ? 27 : (isRight ? 28 : 29); // MERGE_LEFT/RIGHT/UNSPECIFIED
        } else if (lower.contains("fork")) {
            maneuverType = isLeft ? 25 : 26; // FORK_LEFT (25) / FORK_RIGHT (26)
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

        // Clean instruction & road name (strip leading "80 m · ")
        String cleanedTitle = LEADING_DIST_STRIP.matcher(title).replaceFirst("").trim();
        String instructionText = !cleanedTitle.isEmpty() ? cleanedTitle : title;
        String roadName = !text.isEmpty() ? text : instructionText;
        roadName = roadName.replaceAll("(?i)^\\s*towards?\\s+", "").trim();
        if (roadName.length() > 64) roadName = roadName.substring(0, 64);

        activeNavPackage = sbn.getPackageName();
        NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                roadName, instructionText, maneuverType, turnSide, turnNumber,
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
'@

Write-Host ""
Write-Host "Done! Fixed VF7 HUD protocol (0x8006 + 0x8007 + fixed 0x8004 ManeuverType, removed rejected 0x8005)."
Write-Host "Rebuild and reinstall the APK to see turn arrows, distance, and instructions on your VF7 HUD!"

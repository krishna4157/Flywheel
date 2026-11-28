$ErrorActionPreference = "Stop"

if (-not (Test-Path "app/src/main/java/io/benwiegand/projection/geargrinder")) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

function Write-Utf8File([string]$Path, [string]$Content) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $Path), $Content, $utf8NoBom)
    Write-Host "Updated: $Path"
}

# ==============================================================================
# 1. Create NavigationChannelMeta.java (parses field 8 / Channel 11)
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/proto/data/readable/nav/NavigationChannelMeta.java" @'
package io.benwiegand.projection.geargrinder.proto.data.readable.nav;

import android.util.Log;

import java.util.List;
import java.util.Map;

import io.benwiegand.projection.geargrinder.proto.ProtoParser;
import io.benwiegand.projection.geargrinder.proto.data.readable.ChannelMeta;

public record NavigationChannelMeta(
        int channelId,
        int minimumIntervalMs,
        int instrumentClusterType
) implements ChannelMeta {
    private static final String TAG = NavigationChannelMeta.class.getSimpleName();

    public static NavigationChannelMeta parse(int channelId, byte[] buffer, int offset, int length) {
        try {
            Map<Integer, List<ProtoParser.ProtoField>> fields = ProtoParser.parse(buffer, offset, length);
            int minIntervalMs = ProtoParser.getSingleUnsignedInteger32(buffer, fields.get(1), 1500);
            int clusterType = ProtoParser.getSingleUnsignedInteger32(buffer, fields.get(2), 2);
            return new NavigationChannelMeta(channelId, minIntervalMs, clusterType);
        } catch (Throwable t) {
            Log.e(TAG, "failed to parse NavigationChannelMeta for channel " + channelId, t);
            return new NavigationChannelMeta(channelId, 1500, 2);
        }
    }
}
'@

# ==============================================================================
# 2. Create NavigationBridge.java (connects NotificationService -> NavigationStatusChannel)
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/channel/NavigationBridge.java" @'
package io.benwiegand.projection.geargrinder.channel;

public final class NavigationBridge {
    public record NavUpdate(
            String roadName,
            int turnSide,
            int turnEvent,
            int turnNumber,
            int distanceMeters,
            int displayDistanceE3,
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
# 3. Create NavigationStatusChannel.java (AAP Channel 11 HUD Sender)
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

    // AAP NavigationStatusChannel message IDs (receiverLib 4.x / ENUM mode)
    private static final int NAV_CMD_INSTRUMENT_CLUSTER_START = 0x8001;
    private static final int NAV_CMD_INSTRUMENT_CLUSTER_STOP  = 0x8002;
    private static final int NAV_CMD_STATUS                   = 0x8003;
    private static final int NAV_CMD_NEXT_TURN_EVENT          = 0x8004;
    private static final int NAV_CMD_NEXT_TURN_DISTANCE_EVENT = 0x8005;

    // NavigationStatus.Status enum
    private static final int NAV_STATUS_ACTIVE   = 1;
    private static final int NAV_STATUS_INACTIVE = 2;

    // ControlChannel NavigationFocusRequest type
    private static final int NAV_FOCUS_NATIVE    = 1;
    private static final int NAV_FOCUS_PROJECTED = 2;

    private final MessageBroker mb;
    private final NavigationChannelMeta channelMeta;
    private final IntConsumer navFocusRequester;
    private final MessageBroker.MessageSendParameters controlMessageParams;
    private final MessageBroker.MessageSendParameters messageParams;

    private volatile boolean channelOpen = false;
    private volatile boolean navActive = false;
    private long lastDistanceSentMs = 0L;
    private String lastRoadSent = null;
    private int lastTurnEventSent = -1;
    private int lastTurnSideSent = -1;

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
        if (channelOpen && navActive) {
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
                || update.turnEvent() != lastTurnEventSent
                || update.turnSide() != lastTurnSideSent;

        long now = System.currentTimeMillis();
        long minInterval = Math.max(1000, channelMeta.minimumIntervalMs());
        if (!turnChanged && (now - lastDistanceSentMs) < minInterval) {
            return;
        }

        if (turnChanged) {
            sendNextTurnEvent(update.roadName(), update.turnSide(), update.turnEvent(), update.turnNumber());
            lastRoadSent = update.roadName();
            lastTurnEventSent = update.turnEvent();
            lastTurnSideSent = update.turnSide();
        }

        if (update.distanceMeters() >= 0) {
            sendNextTurnDistanceEvent(
                    update.distanceMeters(),
                    -1,
                    update.displayDistanceE3(),
                    update.displayDistanceUnit()
            );
            lastDistanceSentMs = now;
        }
    }

    @Override
    public synchronized void onNavigationEnded() {
        if (!channelOpen || !mb.isAlive() || !navActive) return;
        navActive = false;
        lastRoadSent = null;
        lastTurnEventSent = -1;
        lastTurnSideSent = -1;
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

    private void sendNextTurnEvent(String road, int turnSide, int turnEvent, int turnNumber) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        if (road != null && !road.isEmpty()) {
            writeStringField(out, 1, road);
        }
        if (turnSide > 0) {
            writeVarintField(out, 2, turnSide);
        }
        if (turnEvent > 0) {
            writeVarintField(out, 3, turnEvent);
        }
        if (turnNumber > 0) {
            writeVarintField(out, 5, turnNumber);
        }
        Log.d(TAG, "sending NavigationNextTurnEvent road=\"" + road
                + "\" side=" + turnSide + " event=" + turnEvent + " num=" + turnNumber);
        mb.sendMessage(messageParams, NAV_CMD_NEXT_TURN_EVENT, out.toByteArray());
    }

    private void sendNextTurnDistanceEvent(int distanceMeters, int timeToTurnSec, int displayDistanceE3, int displayDistanceUnit) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        writeVarintField(out, 1, distanceMeters);
        if (timeToTurnSec >= 0) {
            writeVarintField(out, 2, timeToTurnSec);
        }
        if (displayDistanceE3 >= 0) {
            writeVarintField(out, 3, displayDistanceE3);
        }
        if (displayDistanceUnit > 0) {
            writeVarintField(out, 4, displayDistanceUnit);
        }
        Log.d(TAG, "sending NavigationNextTurnDistanceEvent dist=" + distanceMeters
                + "m e3=" + displayDistanceE3 + " unit=" + displayDistanceUnit);
        mb.sendMessage(messageParams, NAV_CMD_NEXT_TURN_DISTANCE_EVENT, out.toByteArray());
    }

    private static void writeVarintField(ByteArrayOutputStream out, int fieldNumber, long value) {
        writeRawVarint(out, ((long) fieldNumber << 3));
        writeRawVarint(out, value);
    }

    private static void writeStringField(ByteArrayOutputStream out, int fieldNumber, String value) {
        byte[] bytes = value.getBytes(StandardCharsets.UTF_8);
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
# 4. Update ChannelMeta.java to parse field 8 into NavigationChannelMeta
# ==============================================================================

$cmPath = "app/src/main/java/io/benwiegand/projection/geargrinder/proto/data/readable/ChannelMeta.java"
$cmText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $cmPath))

if ($cmText -notmatch 'NavigationChannelMeta') {
    $cmText = $cmText -replace '(import io\.benwiegand\.projection\.geargrinder\.proto\.data\.readable\.sensor\.SensorChannelMeta;)', "`$1`nimport io.benwiegand.projection.geargrinder.proto.data.readable.nav.NavigationChannelMeta;"
    $cmText = $cmText.Replace(
        "            // known fields but not yet parsed/implemented`r`n            for (int fieldNumber : new int[] {5, 6, 8, 12}) {",
        "            // navigation status channel meta (field 8)`r`n            metaField = ProtoParser.getSingle(fields.get(8), ProtoParser.ProtoVarData.class);`r`n            if (metaField != null)`r`n                return NavigationChannelMeta.parse(channelId, buffer, metaField.offset(), metaField.length());`r`n`r`n            // known fields but not yet parsed/implemented`r`n            for (int fieldNumber : new int[] {5, 6, 12}) {"
    )
    $cmText = $cmText.Replace(
        "            // known fields but not yet parsed/implemented`n            for (int fieldNumber : new int[] {5, 6, 8, 12}) {",
        "            // navigation status channel meta (field 8)`n            metaField = ProtoParser.getSingle(fields.get(8), ProtoParser.ProtoVarData.class);`n            if (metaField != null)`n                return NavigationChannelMeta.parse(channelId, buffer, metaField.offset(), metaField.length());`n`n            // known fields but not yet parsed/implemented`n            for (int fieldNumber : new int[] {5, 6, 12}) {"
    )
    Write-Utf8File $cmPath $cmText
} else {
    Write-Host "NavigationChannelMeta already wired in ChannelMeta.java"
}

# ==============================================================================
# 5. Update ControlChannel.java to initialize NavigationStatusChannel & handle Nav Focus (13/14)
# ==============================================================================

$ccPath = "app/src/main/java/io/benwiegand/projection/geargrinder/channel/ControlChannel.java"
$ccText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $ccPath))

if ($ccText -notmatch 'NavigationStatusChannel') {
    $ccText = $ccText -replace '(import io\.benwiegand\.projection\.geargrinder\.proto\.data\.readable\.sensor\.SensorChannelMeta;)', "`$1`nimport io.benwiegand.projection.geargrinder.proto.data.readable.nav.NavigationChannelMeta;"
    $ccText = $ccText.Replace(
        '    private SensorChannel sensorChannel = null;',
        "    private SensorChannel sensorChannel = null;`n    private NavigationStatusChannel navigationStatusChannel = null;"
    )
    $ccText = $ccText.Replace(
        '        if (sensorChannel != null) sensorChannel.destroy();',
        "        if (sensorChannel != null) sensorChannel.destroy();`n        if (navigationStatusChannel != null) navigationStatusChannel.destroy();"
    )

    $navCase = @'
            case NavigationChannelMeta ncm -> {
                if (navigationStatusChannel != null) {
                    Log.w(TAG, "multiple navigation channels!");
                    continue;
                }
                Log.d(TAG, "init navigation channel: " + ncm);
                navigationStatusChannel = new NavigationStatusChannel(mb, ncm, this::sendNavigationFocusRequest);
                navigationStatusChannel.openChannel();
            }
            case null ->
'@
    $ccText = $ccText.Replace('            case null ->', $navCase)

    $navFocusMethod = @'
    private void sendNavigationFocusRequest(int focusType) {
        if (!mb.isAlive()) return;
        byte[] payload = new byte[] { 0x08, (byte) focusType }; // field 1 = focusType
        Log.d(TAG, "sending NavigationFocusRequest type=" + focusType);
        mb.sendMessage(encryptedParams, 13, payload);
    }

    @Override
    public void onProjectionStarted() {
'@
    $ccText = $ccText.Replace("    @Override`r`n    public void onProjectionStarted() {", $navFocusMethod)
    $ccText = $ccText.Replace("    @Override`n    public void onProjectionStarted() {", $navFocusMethod)

    $navFocusRespCase = @'
            case 14 -> {
                Log.d(TAG, "navigation focus response: " + hexDump(buffer, payloadOffset, payloadLength));
            }

            default -> {
'@
    $ccText = $ccText.Replace("            default -> {", $navFocusRespCase)

    Write-Utf8File $ccPath $ccText
} else {
    Write-Host "NavigationStatusChannel already wired in ControlChannel.java"
}

# ==============================================================================
# 6. Update NotificationService.java to parse Google Maps / Waze / Mappls turns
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
            "(\\d+(?:[.,]\\d+)?)\\s*(km|m|mi|ft|yd|kilometers?|meters?|miles?|feet|yards?)\\b",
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
        // overriding onBind() breaks everything, don't ask me how I know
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

        String combined = (title + " | " + text + " | " + subText + " | " + bigText).trim();
        if (combined.replace("|", "").trim().isEmpty()) return;

        Log.d(TAG, "nav notification [" + sbn.getPackageName() + "]: title=\"" + title
                + "\" text=\"" + text + "\" sub=\"" + subText + "\"");

        // Parse distance from title or text
        int distanceMeters = -1;
        int displayDistE3 = -1;
        int displayUnit = 1; // METERS
        Matcher dm = DISTANCE_PATTERN.matcher(title + " " + text);
        if (dm.find()) {
            try {
                double val = Double.parseDouble(dm.group(1).replace(',', '.'));
                String unit = dm.group(2).toLowerCase(Locale.US);
                if (unit.startsWith("km") || unit.startsWith("kilometer")) {
                    distanceMeters = (int) Math.round(val * 1000.0);
                    displayDistE3 = (int) Math.round(val * 1000.0);
                    displayUnit = (val < 10.0) ? 3 : 2; // KILOMETERS_P1 or KILOMETERS
                } else if (unit.startsWith("mi")) {
                    distanceMeters = (int) Math.round(val * 1609.34);
                    displayDistE3 = (int) Math.round(val * 1000.0);
                    displayUnit = (val < 10.0) ? 5 : 4; // MILES_P1 or MILES
                } else if (unit.startsWith("ft") || unit.startsWith("feet")) {
                    distanceMeters = (int) Math.round(val * 0.3048);
                    displayDistE3 = (int) Math.round(val * 1000.0);
                    displayUnit = 6; // FEET
                } else if (unit.startsWith("yd") || unit.startsWith("yard")) {
                    distanceMeters = (int) Math.round(val * 0.9144);
                    displayDistE3 = (int) Math.round(val * 1000.0);
                    displayUnit = 7; // YARDS
                } else {
                    distanceMeters = (int) Math.round(val);
                    displayDistE3 = (int) Math.round(val * 1000.0);
                    displayUnit = 1; // METERS
                }
            } catch (NumberFormatException ignored) {}
        }

        String lower = (title + " " + text + " " + bigText).toLowerCase(Locale.US);
        int turnSide = 3;  // UNSPECIFIED
        int turnEvent = 14; // STRAIGHT default
        int turnNumber = 0;

        if (lower.contains("left")) turnSide = 1;
        else if (lower.contains("right")) turnSide = 2;

        Matcher em = EXIT_NUM_PATTERN.matcher(lower);
        if (em.find()) {
            try { turnNumber = Integer.parseInt(em.group(1)); } catch (NumberFormatException ignored) {}
        }

        if (lower.contains("u-turn") || lower.contains("uturn") || lower.contains("make a u")) {
            turnEvent = 6; // U_TURN
        } else if (lower.contains("roundabout")) {
            turnEvent = turnNumber > 0 ? 13 : 11; // ROUNDABOUT_ENTER_AND_EXIT or ENTER
        } else if (lower.contains("sharp")) {
            turnEvent = 5; // SHARP_TURN
        } else if (lower.contains("slight") || lower.contains("bear")) {
            turnEvent = 3; // SLIGHT_TURN
        } else if (lower.contains("off-ramp") || lower.contains("exit") || lower.contains("take the exit")) {
            turnEvent = 8; // OFF_RAMP
        } else if (lower.contains("on-ramp") || lower.contains("ramp")) {
            turnEvent = 7; // ON_RAMP
        } else if (lower.contains("merge")) {
            turnEvent = 10; // MERGE
        } else if (lower.contains("fork") || lower.contains("keep left") || lower.contains("keep right")) {
            turnEvent = 9; // FORK
        } else if (lower.contains("destination") || lower.contains("arrive") || lower.contains("arrived")) {
            turnEvent = 19; // DESTINATION
        } else if (lower.contains("turn") || turnSide == 1 || turnSide == 2) {
            turnEvent = 4; // TURN
        } else {
            turnEvent = 14; // STRAIGHT
        }

        // Clean road name: prefer text if title is mostly distance, else title
        String roadName = !text.isEmpty() ? text : title;
        if (DISTANCE_PATTERN.matcher(roadName).matches() && !title.isEmpty()) {
            roadName = title;
        }
        roadName = roadName.replaceAll("(?i)^\\s*towards?\\s+", "").trim();
        if (roadName.length() > 64) roadName = roadName.substring(0, 64);

        activeNavPackage = sbn.getPackageName();
        NavigationBridge.postUpdate(new NavigationBridge.NavUpdate(
                roadName, turnSide, turnEvent, turnNumber,
                distanceMeters, displayDistE3, displayUnit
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

# ==============================================================================
# 7. Bonus: Add RVX Music (app.rvx.android.apps.youtube.music) as #1 fallback in MediaControlsWidget
# ==============================================================================

$mcwPath = "app/src/main/java/io/benwiegand/projection/geargrinder/projection/ui/MediaControlsWidget.java"
if (Test-Path $mcwPath) {
    $mcwText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mcwPath))
    if ($mcwText -notmatch 'app\.rvx\.android\.apps\.youtube\.music') {
        $mcwText = $mcwText.Replace(
            '"com.google.android.apps.youtube.music",',
            "`"app.rvx.android.apps.youtube.music`",`n            `"com.google.android.apps.youtube.music`","
        )
        Write-Utf8File $mcwPath $mcwText
    }
}

Write-Host ""
Write-Host "Done! VinFast VF7 Channel 11 HUD Navigation Bridge + RVX Music default applied."
Write-Host "Rebuild and reinstall the APK, then test Google Maps navigation in your VF7!"

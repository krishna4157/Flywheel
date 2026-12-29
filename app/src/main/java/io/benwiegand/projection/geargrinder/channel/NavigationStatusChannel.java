// package io.benwiegand.projection.geargrinder.channel;

// import static io.benwiegand.projection.geargrinder.message.AAFrame.COMMAND_ID_LENGTH;
// import static io.benwiegand.projection.geargrinder.protocol.AAConstants.CMD_CHANNEL_OPEN_REQUEST;
// import static io.benwiegand.projection.geargrinder.protocol.AAConstants.CMD_CHANNEL_OPEN_RESPONSE;
// import static io.benwiegand.projection.geargrinder.util.ByteUtil.hexDump;
// import static io.benwiegand.projection.geargrinder.util.ByteUtil.readUInt16;

// import android.util.Log;

// import java.io.ByteArrayOutputStream;
// import java.nio.charset.StandardCharsets;
// import java.util.Objects;
// import java.util.function.IntConsumer;

// import io.benwiegand.projection.geargrinder.callback.MessageListener;
// import io.benwiegand.projection.geargrinder.message.MessageBroker;
// import io.benwiegand.projection.geargrinder.proto.data.readable.ChannelOpenResponse;
// import io.benwiegand.projection.geargrinder.proto.data.readable.nav.NavigationChannelMeta;
// import io.benwiegand.projection.geargrinder.proto.data.writable.ChannelOpenRequest;

// public class NavigationStatusChannel implements MessageListener, NavigationBridge.Listener {
//     private static final String TAG = NavigationStatusChannel.class.getSimpleName();

//     // AAP NavigationStatusChannel message IDs (receiverLib 4.1)
//     private static final int NAV_CMD_INSTRUMENT_CLUSTER_START = 0x8001;
//     private static final int NAV_CMD_INSTRUMENT_CLUSTER_STOP  = 0x8002;
//     private static final int NAV_CMD_STATUS                   = 0x8003;
//     private static final int NAV_CMD_TURN_EVENT               = 0x8004;
//     private static final int NAV_CMD_NOTIFICATION             = 0x8006;
//     private static final int NAV_CMD_NEXT_TURN_DISTANCE_EVENT = 0x8007;

//     private static final int NAV_STATUS_ACTIVE   = 1;
//     private static final int NAV_STATUS_INACTIVE = 2;

//     private static final int NAV_FOCUS_NATIVE    = 1;
//     private static final int NAV_FOCUS_PROJECTED = 2;

//     private final MessageBroker mb;
//     private final NavigationChannelMeta channelMeta;
//     private final IntConsumer navFocusRequester;
//     private final MessageBroker.MessageSendParameters controlMessageParams;
//     private final MessageBroker.MessageSendParameters messageParams;

//     private volatile boolean channelOpen = false;
//     private volatile boolean navActive = false;
//     private long lastUpdateSentMs = 0L;
//     private String lastRoadSent = null;
//     private int lastManeuverSent = -1;
//     private int lastDistanceSent = -1;

//     public NavigationStatusChannel(MessageBroker mb, NavigationChannelMeta channelMeta, IntConsumer navFocusRequester) {
//         this.mb = mb;
//         this.channelMeta = channelMeta;
//         this.navFocusRequester = navFocusRequester;
//         this.controlMessageParams = new MessageBroker.MessageSendParameters(channelMeta.channelId(), true, true);
//         this.messageParams = new MessageBroker.MessageSendParameters(channelMeta.channelId(), true, false);

//         mb.registerForChannel(channelMeta.channelId(), this);
//         NavigationBridge.setListener(this);
//     }

//     public void destroy() {
//         NavigationBridge.clearListener(this);
//         if (channelOpen && navActive && mb.isAlive()) {
//             sendNavigationStatus(NAV_STATUS_INACTIVE);
//         }
//         channelOpen = false;
//         navActive = false;
//     }

//     public void openChannel() {
//         Log.i(TAG, "sending navigation channel open request (ch=" + channelMeta.channelId()
//                 + ", minInterval=" + channelMeta.minimumIntervalMs()
//                 + "ms, type=" + channelMeta.instrumentClusterType() + ")");
//         mb.sendMessage(controlMessageParams, CMD_CHANNEL_OPEN_REQUEST,
//                 new ChannelOpenRequest(0, channelMeta.channelId()).serialize());
//     }

//     @Override
//     public void onMessage(int channelId, int flags, byte[] buffer, int payloadOffset, int payloadLength) {
//         if (payloadLength < COMMAND_ID_LENGTH) return;
//         int command = readUInt16(buffer, payloadOffset);
//         switch (command) {
//             case CMD_CHANNEL_OPEN_RESPONSE -> {
//                 ChannelOpenResponse response = ChannelOpenResponse.parse(
//                         buffer, payloadOffset + COMMAND_ID_LENGTH, payloadLength - COMMAND_ID_LENGTH);
//                 Log.i(TAG, "navigation channel open response: " + response);
//                 if (response != null && response.status() != ChannelOpenResponse.Status.ERROR) {
//                     channelOpen = true;
//                 }
//             }
//             case NAV_CMD_INSTRUMENT_CLUSTER_START -> {
//                 Log.i(TAG, "headunit sent InstrumentClusterStart");
//                 channelOpen = true;
//             }
//             case NAV_CMD_INSTRUMENT_CLUSTER_STOP -> {
//                 Log.i(TAG, "headunit sent InstrumentClusterStop");
//             }
//             default -> {
//                 Log.d(TAG, "unhandled nav channel command: 0x" + Integer.toHexString(command)
//                         + " payload=" + hexDump(buffer, payloadOffset, payloadLength));
//             }
//         }
//     }

//     @Override
//     public synchronized void onNavigationUpdate(NavigationBridge.NavUpdate update) {
//         if (!channelOpen || !mb.isAlive() || update == null) return;

//         if (!navActive) {
//             navActive = true;
//             if (navFocusRequester != null) {
//                 navFocusRequester.accept(NAV_FOCUS_PROJECTED);
//             }
//             sendNavigationStatus(NAV_STATUS_ACTIVE);
//         }

//         boolean turnChanged = !Objects.equals(update.roadName(), lastRoadSent)
//                 || update.maneuverType() != lastManeuverSent;
//         boolean distChanged = update.distanceMeters() != lastDistanceSent;

//         long now = System.currentTimeMillis();
//         long minInterval = Math.max(1000, channelMeta.minimumIntervalMs());
//         if (!turnChanged && (!distChanged || (now - lastUpdateSentMs) < minInterval)) {
//             return;
//         }

//         // 1. Send modern 0x8006 NavigationNotification (steps -> maneuver + cue + road)
//         if (turnChanged) {
//             sendNavigationNotification(update);
//         }

//         // 2. Send modern 0x8007 NavigationNextTurnDistanceEvent (step_distance + current_road)
//         if (update.distanceMeters() >= 0) {
//             sendNavigationDistanceEvent(update);
//         }

//         // 3. Also send corrected 0x8004 NavigationTurnEvent (road, maneuver_type, turn_direction, distance_meters, unit)
//         sendTurnEvent(update);

//         lastRoadSent = update.roadName();
//         lastManeuverSent = update.maneuverType();
//         lastDistanceSent = update.distanceMeters();
//         lastUpdateSentMs = now;
//     }

//     @Override
//     public synchronized void onNavigationEnded() {
//         if (!channelOpen || !mb.isAlive() || !navActive) return;
//         navActive = false;
//         lastRoadSent = null;
//         lastManeuverSent = -1;
//         lastDistanceSent = -1;
//         sendNavigationStatus(NAV_STATUS_INACTIVE);
//         if (navFocusRequester != null) {
//             navFocusRequester.accept(NAV_FOCUS_NATIVE);
//         }
//     }

//     private void sendNavigationStatus(int status) {
//         ByteArrayOutputStream out = new ByteArrayOutputStream();
//         writeVarintField(out, 1, status);
//         Log.d(TAG, "sending NavigationStatus=" + status);
//         mb.sendMessage(messageParams, NAV_CMD_STATUS, out.toByteArray());
//     }

//     // 0x8006 NavigationNotification { repeated NavigationStep steps = 1; }
//     private void sendNavigationNotification(NavigationBridge.NavUpdate u) {
//         // NavigationManeuver { type = 1; roundabout_exit_number = 2; }
//         ByteArrayOutputStream maneuver = new ByteArrayOutputStream();
//         writeVarintField(maneuver, 1, u.maneuverType());
//         if (u.turnNumber() > 0) {
//             writeVarintField(maneuver, 2, u.turnNumber());
//         }

//         // NavigationText { text = 1; }
//         ByteArrayOutputStream instruction = new ByteArrayOutputStream();
//         String cue = (u.instructionText() != null && !u.instructionText().isEmpty())
//                 ? u.instructionText()
//                 : u.roadName();
//         if (cue != null && !cue.isEmpty()) {
//             writeStringField(instruction, 1, cue);
//         }

//         // NavigationRoadInfo { repeated string road_names = 1; }
//         ByteArrayOutputStream roadInfo = new ByteArrayOutputStream();
//         if (u.roadName() != null && !u.roadName().isEmpty()) {
//             writeStringField(roadInfo, 1, u.roadName());
//         }

//         // NavigationStep { maneuver = 1; instruction = 2; road_info = 4; }
//         ByteArrayOutputStream step = new ByteArrayOutputStream();
//         writeBytesField(step, 1, maneuver.toByteArray());
//         if (instruction.size() > 0) {
//             writeBytesField(step, 2, instruction.toByteArray());
//         }
//         if (roadInfo.size() > 0) {
//             writeBytesField(step, 4, roadInfo.toByteArray());
//         }

//         ByteArrayOutputStream notif = new ByteArrayOutputStream();
//         writeBytesField(notif, 1, step.toByteArray());

//         Log.d(TAG, "sending NavigationNotification(0x8006) maneuver=" + u.maneuverType()
//                 + " cue=\"" + cue + "\" road=\"" + u.roadName() + "\"");
//         mb.sendMessage(messageParams, NAV_CMD_NOTIFICATION, notif.toByteArray());
//     }

//     // 0x8007 NavigationNextTurnDistanceEvent { step_distance = 1; current_road = 3; }
//     private void sendNavigationDistanceEvent(NavigationBridge.NavUpdate u) {
//         // NavigationDistance { meters = 1; display_value = 2; display_units = 3; }
//         ByteArrayOutputStream dist = new ByteArrayOutputStream();
//         writeVarintField(dist, 1, u.distanceMeters());
//         if (u.displayDistanceText() != null && !u.displayDistanceText().isEmpty()) {
//             writeStringField(dist, 2, u.displayDistanceText());
//         }
//         if (u.displayDistanceUnit() > 0) {
//             writeVarintField(dist, 3, u.displayDistanceUnit());
//         }

//         // NavigationStepDistance { distance = 1; }
//         ByteArrayOutputStream stepDist = new ByteArrayOutputStream();
//         writeBytesField(stepDist, 1, dist.toByteArray());

//         ByteArrayOutputStream msg = new ByteArrayOutputStream();
//         writeBytesField(msg, 1, stepDist.toByteArray());
//         if (u.roadName() != null && !u.roadName().isEmpty()) {
//             ByteArrayOutputStream roadText = new ByteArrayOutputStream();
//             writeStringField(roadText, 1, u.roadName());
//             writeBytesField(msg, 3, roadText.toByteArray());
//         }

//         Log.d(TAG, "sending NavigationNextTurnDistanceEvent(0x8007) dist=" + u.distanceMeters()
//                 + "m text=\"" + u.displayDistanceText() + "\" unit=" + u.displayDistanceUnit());
//         mb.sendMessage(messageParams, NAV_CMD_NEXT_TURN_DISTANCE_EVENT, msg.toByteArray());
//     }

//     // 0x8004 NavigationTurnEvent { road_name=1; maneuver_type=2; turn_direction=3; distance_meters=5; distance_unit=6; }
//     private void sendTurnEvent(NavigationBridge.NavUpdate u) {
//         ByteArrayOutputStream out = new ByteArrayOutputStream();
//         if (u.roadName() != null && !u.roadName().isEmpty()) {
//             writeStringField(out, 1, u.roadName());
//         }
//         writeVarintField(out, 2, u.maneuverType());
//         if (u.turnSide() > 0) {
//             writeVarintField(out, 3, u.turnSide());
//         }
//         if (u.distanceMeters() >= 0) {
//             writeVarintField(out, 5, u.distanceMeters());
//             writeVarintField(out, 6, u.displayDistanceUnit());
//         }
//         Log.d(TAG, "sending NavigationTurnEvent(0x8004) road=\"" + u.roadName()
//                 + "\" maneuver=" + u.maneuverType() + " side=" + u.turnSide()
//                 + " dist=" + u.distanceMeters() + " unit=" + u.displayDistanceUnit());
//         mb.sendMessage(messageParams, NAV_CMD_TURN_EVENT, out.toByteArray());
//     }

//     private static void writeVarintField(ByteArrayOutputStream out, int fieldNumber, long value) {
//         writeRawVarint(out, ((long) fieldNumber << 3));
//         writeRawVarint(out, value);
//     }

//     private static void writeStringField(ByteArrayOutputStream out, int fieldNumber, String value) {
//         writeBytesField(out, fieldNumber, value.getBytes(StandardCharsets.UTF_8));
//     }

//     private static void writeBytesField(ByteArrayOutputStream out, int fieldNumber, byte[] bytes) {
//         writeRawVarint(out, ((long) fieldNumber << 3) | 2L);
//         writeRawVarint(out, bytes.length);
//         out.write(bytes, 0, bytes.length);
//     }

//     private static void writeRawVarint(ByteArrayOutputStream out, long value) {
//         long v = value;
//         while ((v & ~0x7FL) != 0) {
//             out.write((int) ((v & 0x7FL) | 0x80L));
//             v >>>= 7;
//         }
//         out.write((int) v);
//     }
// }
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
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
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
    private final ExecutorService sendExecutor = Executors.newSingleThreadExecutor(r -> new Thread(r, "nav-status-sender"));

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
        if (!sendExecutor.isShutdown()) {
            sendExecutor.execute(() -> {
                try {
                    if (channelOpen && navActive && mb.isAlive()) {
                        sendNavigationStatus(NAV_STATUS_INACTIVE);
                    }
                } catch (Throwable t) {
                    Log.w(TAG, "error sending inactive nav status on destroy", t);
                } finally {
                    channelOpen = false;
                    navActive = false;
                }
            });
            sendExecutor.shutdown();
        } else {
            channelOpen = false;
            navActive = false;
        }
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
    public void onNavigationUpdate(NavigationBridge.NavUpdate update) {
        if (update == null || sendExecutor.isShutdown()) return;
        sendExecutor.execute(() -> handleNavigationUpdateOnWorker(update));
    }

    private synchronized void handleNavigationUpdateOnWorker(NavigationBridge.NavUpdate update) {
        if (!channelOpen || !mb.isAlive() || update == null) return;
        try {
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
        } catch (Throwable t) {
            Log.w(TAG, "error sending nav update", t);
        }
    }

    @Override
    public void onNavigationEnded() {
        if (sendExecutor.isShutdown()) return;
        sendExecutor.execute(this::handleNavigationEndedOnWorker);
    }

    private synchronized void handleNavigationEndedOnWorker() {
        if (!channelOpen || !mb.isAlive() || !navActive) return;
        try {
            navActive = false;
            lastRoadSent = null;
            lastManeuverSent = -1;
            lastDistanceSent = -1;
            sendNavigationStatus(NAV_STATUS_INACTIVE);
            if (navFocusRequester != null) {
                navFocusRequester.accept(NAV_FOCUS_NATIVE);
            }
        } catch (Throwable t) {
            Log.w(TAG, "error sending nav ended", t);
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
        // NavigationManeuver { type = 1; roundabout_exit_number = 2; roundabout_exit_angle = 3; }
        ByteArrayOutputStream maneuver = new ByteArrayOutputStream();
        writeVarintField(maneuver, 1, u.maneuverType());
        if (u.turnNumber() > 0) {
            writeVarintField(maneuver, 2, u.turnNumber());
            int exitAngle = switch (u.turnNumber()) {
                case 1 -> 90;
                case 2 -> 180;
                case 3 -> 270;
                default -> 360;
            };
            writeVarintField(maneuver, 3, exitAngle);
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

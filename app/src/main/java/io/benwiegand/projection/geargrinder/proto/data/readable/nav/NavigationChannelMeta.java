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
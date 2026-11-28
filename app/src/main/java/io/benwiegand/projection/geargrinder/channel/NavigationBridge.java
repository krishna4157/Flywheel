package io.benwiegand.projection.geargrinder.channel;

import java.util.Set;
import java.util.concurrent.CopyOnWriteArraySet;

public final class NavigationBridge {
    public record NavUpdate(
            String roadName,
            String instructionText,
            String subText,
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

    private static final Set<Listener> listeners = new CopyOnWriteArraySet<>();
    private static volatile NavUpdate lastUpdate = null;

    private NavigationBridge() {}

    public static void addListener(Listener listener) {
        if (listener == null) return;
        listeners.add(listener);
        NavUpdate pending = lastUpdate;
        if (pending != null) {
            listener.onNavigationUpdate(pending);
        }
    }

    public static void removeListener(Listener listener) {
        if (listener != null) listeners.remove(listener);
    }

    // Backwards-compatible aliases used by NavigationStatusChannel
    public static void setListener(Listener listener) {
        addListener(listener);
    }

    public static void clearListener(Listener listener) {
        removeListener(listener);
    }

    public static void postUpdate(NavUpdate update) {
        lastUpdate = update;
        for (Listener l : listeners) {
            l.onNavigationUpdate(update);
        }
    }

    public static void postEnded() {
        lastUpdate = null;
        for (Listener l : listeners) {
            l.onNavigationEnded();
        }
    }
}
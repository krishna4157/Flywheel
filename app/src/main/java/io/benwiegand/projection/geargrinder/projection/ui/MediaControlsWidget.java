package io.benwiegand.projection.geargrinder.projection.ui;

import static android.media.session.PlaybackState.*;
import static android.media.session.PlaybackState.STATE_SKIPPING_TO_QUEUE_ITEM;
import static android.media.session.PlaybackState.STATE_STOPPED;

import static io.benwiegand.projection.geargrinder.util.UiUtil.dpToPx;

import android.content.ComponentName;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSession;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.util.Deque;
import java.util.LinkedList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.function.Supplier;

import io.benwiegand.projection.geargrinder.NotificationService;
import io.benwiegand.projection.geargrinder.PackageService;
import io.benwiegand.projection.geargrinder.R;
import io.benwiegand.projection.geargrinder.pm.AppRecord;
import io.benwiegand.projection.geargrinder.projection.ui.task.ProjectionTaskManager;
import io.benwiegand.projection.geargrinder.settings.SettingsManager;
import io.benwiegand.projection.geargrinder.thread.ResourceLoaderThread;

public class MediaControlsWidget {
    private static final String TAG = MediaControlsWidget.class.getSimpleName();

    private static final boolean LOG_DEBUG = false;
    private static final String PREFS_NAME = "flywheel_media_prefs";
    private static final String KEY_SELECTED_MUSIC_PKG = "selected_music_package";

    private static final String[] FALLBACK_MUSIC_PACKAGES = new String[] {
            "app.rvx.android.apps.youtube.music",
            "com.google.android.apps.youtube.music",
            "com.spotify.music",
            "com.apple.android.music",
            "com.amazon.mp3",
            "com.jio.media.jiobeats",
            "com.gaana",
            "com.bsbportal.music"
    };

    private final Context context;
    private final View root;
    private final Handler handler;

    private final ProjectionTaskManager taskManager;
    private final Supplier<Optional<PackageService.ServiceBinder>> getPackageBinder;
    private final SharedPreferences mediaPrefs;

    private final ResourceLoaderThread artLoaderThread;
    private Object artLoadToken = new Object();
    private String lastExtractedArtHex = null;
    private boolean lastSessionPlaying = false;
    private final Runnable pendingRevertLightTask = this::runPendingRevertLight; private void runPendingRevertLight() { if (!lastSessionPlaying && context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.setDynamicMediaLightColor(null); }

    private final ComponentName notificationListenerComponent;
    private final MediaSessionManager mediaSessionManager;

    private final Deque<SessionWrapper> orderedMediaSessions = new LinkedList<>();
    private boolean launcherVisible = true;
    private boolean enabledInSettings = true;

    public MediaControlsWidget(View root, Handler handler, ProjectionTaskManager taskManager, Supplier<Optional<PackageService.ServiceBinder>> getPackageBinder, SettingsManager settingsManager) {
        context = root.getContext();
        this.root = root;
        this.handler = handler;
        this.taskManager = taskManager;
        this.getPackageBinder = getPackageBinder;
        this.mediaPrefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);

        artLoaderThread = new ResourceLoaderThread(handler, -1);

        notificationListenerComponent = new ComponentName(context, NotificationService.class);
        mediaSessionManager = context.getSystemService(MediaSessionManager.class);

        enabledInSettings = settingsManager.isShowMediaControlsEnabled();
        if (!enabledInSettings) {
            hide();
            return;
        }

        View touchTarget = root.findViewById(R.id.touch_target);
        if (touchTarget != null) touchTarget.setOnClickListener(v -> openNowPlayingApp());

        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (emptyContainer != null) emptyContainer.setOnClickListener(v -> openSelectedMusicApp());

        root.findViewById(R.id.skip_prev_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.skipPrev();
        });
        root.findViewById(R.id.play_pause_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.playPause();
        });
        root.findViewById(R.id.skip_next_button).setOnClickListener(v -> {
            SessionWrapper session = getActiveSession();
            if (session == null) return;
            session.skipNext();
        });

        try {
            mediaSessionManager.addOnActiveSessionsChangedListener(activeSessionsChangedListener, notificationListenerComponent, handler);
            onActiveMediaSessionsChanged(mediaSessionManager.getActiveSessions(notificationListenerComponent));
        } catch (SecurityException e) {
            Log.w(TAG, "missing permission for media controls: " + e);
            showEmptyState();
        }
    }

    public void skipNextFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipNext();
    }

    public void skipPrevFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipPrev();
    }

    public void playPauseFromBar() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.playPause();
    }

    public interface PlaybackStateListener {
        void onPlayingChanged(boolean isPlaying);
    }
    private PlaybackStateListener playbackStateListener = null;

    public void setPlaybackStateListener(PlaybackStateListener listener) {
        this.playbackStateListener = listener;
        if (listener != null) {
            listener.onPlayingChanged(lastSessionPlaying);
        }
    }
    private final MediaSessionManager.OnActiveSessionsChangedListener activeSessionsChangedListener = this::onActiveMediaSessionsChanged;
    private boolean destroyed = false;

    public void destroy() {
        destroyed = true;
        mediaSessionManager.removeOnActiveSessionsChangedListener(activeSessionsChangedListener);
        for (SessionWrapper session : orderedMediaSessions)
            session.destroy();
        orderedMediaSessions.clear();
    }

    private void hide() {
        root.setVisibility(View.GONE);
    }

    public void setLauncherVisible(boolean visible) {
        this.launcherVisible = visible;
        if (!enabledInSettings) {
            root.setVisibility(View.GONE);
            return;
        }
        root.setVisibility(visible ? View.VISIBLE : View.GONE);
    }

    private void show() {
        if (enabledInSettings && launcherVisible) root.setVisibility(View.VISIBLE);
    }

    private void showEmptyState() {
        show();
        View activeContainer = root.findViewById(R.id.media_active_container);
        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (activeContainer != null) activeContainer.setVisibility(View.GONE);
        if (emptyContainer != null) emptyContainer.setVisibility(View.VISIBLE);
    }

    private void showActiveState() {
        show();
        View activeContainer = root.findViewById(R.id.media_active_container);
        View emptyContainer = root.findViewById(R.id.media_empty_container);
        if (emptyContainer != null) emptyContainer.setVisibility(View.GONE);
        if (activeContainer != null) activeContainer.setVisibility(View.VISIBLE);
    }

    private void updatePlaybackState(SessionWrapper session) {
        ImageButton skipPrevButton = root.findViewById(R.id.skip_prev_button);
        ImageButton playPauseButton = root.findViewById(R.id.play_pause_button);
        ImageButton skipNextButton = root.findViewById(R.id.skip_next_button);
        View bufferingIndicator = root.findViewById(R.id.buffering_indicator);
        View errorIndicator = root.findViewById(R.id.playback_error_indicator);

        playPauseButton.setImageResource(session.isPlaying() ? R.drawable.pause : R.drawable.play_arrow);
        lastSessionPlaying = session.isPlaying() || session.isLoading();
        if (playbackStateListener != null) playbackStateListener.onPlayingChanged(session.isPlaying());
        syncFloorLightWithMedia();
        bufferingIndicator.setVisibility(session.isLoading() ? View.VISIBLE : View.GONE);
        errorIndicator.setVisibility(session.isError() ? View.VISIBLE : View.GONE);

        PlaybackState playbackState = session.getPlaybackState();
        long actions = playbackState != null ? playbackState.getActions() : 0;
        skipPrevButton.setVisibility((actions & ACTION_SKIP_TO_PREVIOUS) != 0 ? View.VISIBLE : View.INVISIBLE);
        skipNextButton.setVisibility((actions & ACTION_SKIP_TO_NEXT) != 0 ? View.VISIBLE : View.INVISIBLE);
    }

    private void updateMetadata(SessionWrapper session) {
        MediaMetadata metadata = session != null ? session.getMetadata() : null;
        ImageView artImageView = root.findViewById(R.id.media_art_image);
        TextView titleView = root.findViewById(R.id.media_title);
        TextView subtitleView = root.findViewById(R.id.media_subtitle);

        artImageView.setImageResource(R.drawable.music);

        if (titleView != null) {
            String title = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_TITLE) : null;
            titleView.setText(title != null && !title.isEmpty() ? title : "Now Playing");
        }
        if (subtitleView != null) {
            String artist = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_ARTIST) : null;
            if (artist == null || artist.isEmpty()) {
                artist = metadata != null ? metadata.getString(MediaMetadata.METADATA_KEY_ALBUM) : null;
            }
            if (artist == null || artist.isEmpty()) {
                artist = session != null ? session.getController().getPackageName() : "";
            }
            subtitleView.setText(artist);
        }

        if (metadata == null) { syncFloorLightWithMedia(); return; }

        Object token = new Object();
        artLoadToken = token;
        artLoaderThread.execute(() -> {
            Bitmap bitmap = metadata.getBitmap(MediaMetadata.METADATA_KEY_ART);
            if (bitmap == null) bitmap = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
            if (bitmap == null) return null;
            int imageSize = (int) dpToPx(context, 48);
            return Bitmap.createScaledBitmap(bitmap, imageSize, imageSize, true);
        }, bitmap -> {
            if (bitmap == null) return;
            if (artLoadToken != token) return;
            artImageView.setImageBitmap(bitmap);
            lastExtractedArtHex = extractVibrantHex(bitmap);
            syncFloorLightWithMedia();
        });
    }

    private void syncFloorLightWithMedia() {
        handler.removeCallbacks(pendingRevertLightTask);
        if (!launcherVisible) return;
        if (lastSessionPlaying) {
            if (lastExtractedArtHex != null && context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) {
                pa.setDynamicMediaLightColor(lastExtractedArtHex);
            }
        } else {
            // Wait 1.2s before reverting so Next/Prev track buffering never flashes white
            handler.postDelayed(pendingRevertLightTask, 1200);
        }
    }

    private static String extractVibrantHex(Bitmap bmp) {
        if (bmp == null || bmp.getWidth() <= 0 || bmp.getHeight() <= 0) return null;
        int w = bmp.getWidth();
        int h = bmp.getHeight();
        int stepX = Math.max(1, w / 12);
        int stepY = Math.max(1, h / 12);
        float[] hsv = new float[3];

        // 12 hue buckets (30 deg each) weighted by saturation * brightness so vibrant album accents win
        float[] bucketWeight = new float[12];
        float[] bucketR = new float[12];
        float[] bucketG = new float[12];
        float[] bucketB = new float[12];

        for (int y = 0; y < h; y += stepY) {
            for (int x = 0; x < w; x += stepX) {
                int px = bmp.getPixel(x, y);
                int a = (px >>> 24) & 0xFF;
                if (a < 128) continue;
                android.graphics.Color.colorToHSV(px, hsv);
                float sat = hsv[1];
                float val = hsv[2];
                // Skip very dark or washed-out neutral pixels
                if (val < 0.16f || sat < 0.14f) continue;

                int bucket = Math.min(11, (int) (hsv[0] / 30f));
                float weight = sat * sat * (0.4f + 0.6f * val);
                bucketWeight[bucket] += weight;
                bucketR[bucket] += ((px >> 16) & 0xFF) * weight;
                bucketG[bucket] += ((px >> 8) & 0xFF) * weight;
                bucketB[bucket] += (px & 0xFF) * weight;
            }
        }

        int best = -1;
        float maxW = 0f;
        for (int i = 0; i < 12; i++) {
            if (bucketWeight[i] > maxW) {
                maxW = bucketWeight[i];
                best = i;
            }
        }

        if (best < 0 || maxW <= 0f) {
            // Monochrome / B&W album cover fallback: soft studio silver-white
            return "#D0D8E4";
        }

        int r = Math.min(255, Math.round(bucketR[best] / maxW));
        int g = Math.min(255, Math.round(bucketG[best] / maxW));
        int b = Math.min(255, Math.round(bucketB[best] / maxW));

        // Lift brightness slightly so dark album art still glows nicely on the showroom floor & top ray
        android.graphics.Color.RGBToHSV(r, g, b, hsv);
        hsv[1] = Math.min(1.0f, Math.max(hsv[1], 0.55f));
        hsv[2] = Math.max(hsv[2], 0.78f);
        int vivid = android.graphics.Color.HSVToColor(hsv);
        return String.format(java.util.Locale.US, "#%06X", (0xFFFFFF & vivid));
    }

    private void updateNowPlaying() {
        SessionWrapper activeSession = getActiveSession();
        if (activeSession == null) {
            lastSessionPlaying = false;
            lastExtractedArtHex = null;
            syncFloorLightWithMedia();
            updateMetadata(null);
            showEmptyState();
            return;
        }
        String pkg = activeSession.getController().getPackageName();
        if (pkg != null && !pkg.isEmpty()) {
            mediaPrefs.edit().putString(KEY_SELECTED_MUSIC_PKG, pkg).apply();
        }
        updatePlaybackState(activeSession);
        updateMetadata(activeSession);
        showActiveState();
    }

    private void onActiveMediaSessionsChanged(@Nullable List<MediaController> mediaControllers) {
        if (destroyed) return;
        Log.d(TAG, "media sessions update: " + mediaControllers);
        if (mediaControllers == null) {
            try {
                mediaControllers = mediaSessionManager.getActiveSessions(notificationListenerComponent);
                Log.d(TAG, "session list: " + mediaControllers);
            } catch (SecurityException e) {
                Log.e(TAG, "missing permission to get media sessions: " + e);
                mediaControllers = List.of();
            }
        }

        if (LOG_DEBUG) {
            for (MediaController controller : mediaControllers) {
                Log.d(TAG, " - " + controller.getPackageName());
                Log.d(TAG, " --- " + controller.getPlaybackState());
            }
        }

        List<SessionWrapper> oldSessions = List.copyOf(orderedMediaSessions);
        orderedMediaSessions.clear();

        for (MediaController controller : mediaControllers) {
            MediaSession.Token token = controller.getSessionToken();
            SessionWrapper session = null;
            for (SessionWrapper oldSession : oldSessions) {
                if (!token.equals(oldSession.getToken())) continue;
                session = oldSession;
                break;
            }

            if (session == null) session = new SessionWrapper(controller);
            orderedMediaSessions.add(session);
        }

        updateNowPlaying();
    }

    private void promoteSessionToActive(SessionWrapper session) {
        Log.v(TAG, "promoting session to active: " + session);
        orderedMediaSessions.remove(session);
        orderedMediaSessions.addFirst(session);
        updateNowPlaying();
    }

    private SessionWrapper getActiveSession() {
        return orderedMediaSessions.peekFirst();
    }

    private MediaController getActiveMediaController() {
        SessionWrapper session = getActiveSession();
        if (session == null) return null;
        return session.getController();
    }

    private Optional<AppRecord> getActiveMediaApp() {
        MediaController activeSession = getActiveMediaController();
        if (activeSession == null) return Optional.empty();
        return getPackageBinder.get()
                .map(b -> b.getApp(activeSession.getPackageName()));
    }

    private void openNowPlayingApp() {
        Optional<AppRecord> app = getActiveMediaApp();
        if (app.isPresent()) {
            View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.showAppContentAndHideMediaCard(); taskManager.dynamicOpen(app.get());
        } else {
            openSelectedMusicApp();
        }
    }

    private void openSelectedMusicApp() {
        Optional<PackageService.ServiceBinder> binderOpt = getPackageBinder.get();
        if (binderOpt.isEmpty()) return;
        PackageService.ServiceBinder binder = binderOpt.get();

        String savedPkg = mediaPrefs.getString(KEY_SELECTED_MUSIC_PKG, null);
        if (savedPkg != null) {
            AppRecord savedApp = binder.getApp(savedPkg);
            if (savedApp != null) {
                View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.showAppContentAndHideMediaCard(); taskManager.dynamicOpen(savedApp);
                return;
            }
        }

        for (String pkg : FALLBACK_MUSIC_PACKAGES) {
            AppRecord app = binder.getApp(pkg);
            if (app != null) {
                mediaPrefs.edit().putString(KEY_SELECTED_MUSIC_PKG, pkg).apply();
                View rootWin = root.getRootView(); View cf = rootWin.findViewById(R.id.content_frame); if (cf != null) cf.setVisibility(View.VISIBLE); setLauncherVisible(false); if (context instanceof io.benwiegand.projection.geargrinder.ProjectionActivity pa) pa.showAppContentAndHideMediaCard(); taskManager.dynamicOpen(app);
                return;
            }
        }
    }

    private class SessionWrapper extends MediaController.Callback {
        private final MediaController controller;
        private int state = STATE_NONE;

        public SessionWrapper(MediaController controller) {
            this.controller = controller;
            PlaybackState playbackState = controller.getPlaybackState();
            if (playbackState != null) state = playbackState.getState();

            controller.registerCallback(this, handler);
        }

        public void skipNextFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipNext();
    }

    public void skipPrevFromSwipe() {
        SessionWrapper session = getActiveSession();
        if (session != null) session.skipPrev();
    }
    public void destroy() {
            controller.unregisterCallback(this);
        }

        public boolean isPlaying() {
            return switch (state) {
                case STATE_PLAYING,
                     STATE_FAST_FORWARDING,
                     STATE_REWINDING,
                     STATE_BUFFERING,
                     STATE_CONNECTING,
                     STATE_SKIPPING_TO_PREVIOUS,
                     STATE_SKIPPING_TO_QUEUE_ITEM,
                     STATE_SKIPPING_TO_NEXT -> true;
                case STATE_PAUSED,
                     STATE_STOPPED,
                     STATE_NONE,
                     STATE_ERROR -> false;
                default -> {
                    Log.wtf(TAG, "unhandled playback state: " + state, new AssertionError());
                    yield false;
                }
            };
        }

        public boolean isLoading() {
            return switch (state) {
                case STATE_BUFFERING,
                     STATE_CONNECTING,
                     STATE_SKIPPING_TO_PREVIOUS,
                     STATE_SKIPPING_TO_QUEUE_ITEM,
                     STATE_SKIPPING_TO_NEXT -> true;
                default -> false;
            };
        }

        public boolean isError() {
            return state == STATE_ERROR;
        }

        public MediaController getController() {
            return controller;
        }

        public PlaybackState getPlaybackState() {
            return controller.getPlaybackState();
        }

        public MediaMetadata getMetadata() {
            return controller.getMetadata();
        }

        public MediaSession.Token getToken() {
            return controller.getSessionToken();
        }

        private void sendKeyPress(MediaController mediaController, int keyCode) {
            if (!mediaController.dispatchMediaButtonEvent(new KeyEvent(KeyEvent.ACTION_DOWN, keyCode)))
                Log.e(TAG, "media key down failed");

            if (!mediaController.dispatchMediaButtonEvent(new KeyEvent(KeyEvent.ACTION_UP, keyCode)))
                Log.e(TAG, "media key up failed");
        }

        public void skipPrev() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for skip prev");
                controller.getTransportControls().skipToPrevious();
                return;
            }

            Log.i(TAG, "using media button for skip prev");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_PREVIOUS);
        }

        public void playPause() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for play/pause");
                if (isPlaying()) {
                    controller.getTransportControls().pause();
                } else {
                    controller.getTransportControls().play();
                }
                return;
            }

            Log.i(TAG, "using media button for play/pause");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE);
        }

        public void skipNext() {
            if ((controller.getFlags() & MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS) != 0) {
                Log.i(TAG, "using transport controls for skip next");
                controller.getTransportControls().skipToNext();
                return;
            }

            Log.i(TAG, "using media button for skip next");
            sendKeyPress(controller, KeyEvent.KEYCODE_MEDIA_NEXT);
        }

        @Override
        public void onMetadataChanged(@Nullable MediaMetadata metadata) {
            if (getActiveSession() == this)
                updateMetadata(this);
        }

        @Override
        public void onPlaybackStateChanged(@Nullable PlaybackState playbackState) {
            SessionWrapper activeSession = getActiveSession();
            boolean wasPlaying = isPlaying();
            state = playbackState != null ? playbackState.getState() : STATE_NONE;
            boolean playingTransition = isPlaying() && !wasPlaying;
            boolean playingInactive = isPlaying() && activeSession != null && !activeSession.isPlaying();
            if (activeSession != this && (playingInactive || playingTransition)) {
                if (playingInactive) Log.d(TAG, "non-active session is playing while active session isn't");
                if (playingTransition) Log.d(TAG, "non-active session just started playing");
                promoteSessionToActive(this);
                return;
            }

            if (getActiveSession() == this)
                updatePlaybackState(this);
        }

        @Override
        public boolean equals(Object o) {
            if (!(o instanceof SessionWrapper that)) return false;
            return Objects.equals(controller.getSessionToken(), that.controller.getSessionToken());
        }

        @Override
        public int hashCode() {
            return Objects.hashCode(controller.getSessionToken().hashCode());
        }

        @NonNull
        @Override
        public String toString() {
            return controller.getPackageName() + ": " + getPlaybackState();
        }
    }

}

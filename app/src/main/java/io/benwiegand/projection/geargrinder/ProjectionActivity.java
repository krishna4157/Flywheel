package io.benwiegand.projection.geargrinder;

import static androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE;

import android.annotation.SuppressLint;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Color;
import android.os.Binder;
import android.os.Build;
import android.widget.ImageView;
import android.widget.TextView;
import io.benwiegand.projection.geargrinder.channel.NavigationBridge;
import android.view.MotionEvent;
import android.view.ViewGroup;
import android.view.animation.OvershootInterpolator;
import android.widget.ImageButton;
import android.content.pm.ActivityInfo;
import com.example.liquidglass.LiquidGlassView;
import android.media.AudioManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import androidx.activity.OnBackPressedCallback;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import androidx.webkit.WebViewAssetLoader;

import io.benwiegand.projection.geargrinder.callback.AppLauncherListener;
import io.benwiegand.projection.geargrinder.callback.IPCConnectionListener;
import io.benwiegand.projection.geargrinder.exception.UserFriendlyException;
import io.benwiegand.projection.geargrinder.makeshiftbind.MakeshiftBind;
import io.benwiegand.projection.geargrinder.callback.MakeshiftBindCallback;
import io.benwiegand.projection.geargrinder.pm.AppRecord;
import io.benwiegand.projection.geargrinder.projection.ui.BatteryIndicator;
import io.benwiegand.projection.geargrinder.projection.ui.MediaControlsWidget;
import io.benwiegand.projection.geargrinder.projection.ui.NotificationDisplay;
import io.benwiegand.projection.geargrinder.projection.ui.PhoneCallDisplay;
import io.benwiegand.projection.geargrinder.projection.ui.task.ProjectionTask;
import io.benwiegand.projection.geargrinder.projection.ui.NetworkIndicators;
import io.benwiegand.projection.geargrinder.projection.ui.task.ProjectionTaskManager;
import io.benwiegand.projection.geargrinder.service.GeargrinderServiceConnector;
import io.benwiegand.projection.geargrinder.projection.ui.AppDock;
import io.benwiegand.projection.geargrinder.projection.ui.AppDrawer;
import io.benwiegand.projection.geargrinder.projection.ui.ProjectionModal;
import io.benwiegand.projection.geargrinder.settings.SettingsManager;
import io.benwiegand.projection.libprivd.IPrivd;

public class ProjectionActivity extends AppCompatActivity implements MakeshiftBindCallback, IPCConnectionListener, GeargrinderServiceConnector.ConnectionListener, AppDock.Listener, AppLauncherListener, ProjectionTaskManager.Listener {
    public static final String EXTRA_PREVIEW_MODE = "io.benwiegand.projection.geargrinder.PREVIEW_MODE";
    private boolean previewMode = false;
    private static final String TAG = ProjectionActivity.class.getSimpleName();
    private static final String HOMESCREEN_URL = "https://appassets.androidplatform.net/assets/homescreen/index.html";

    private final Handler handler = new Handler(Looper.getMainLooper());

    private final ActivityBinder binder = new ActivityBinder();
    private MakeshiftBind makeshiftBind;

    private SettingsManager settingsManager;
    private ProjectionTaskManager taskManager;
    private AppDock appDock;
    private AppDrawer appDrawer;
    private BatteryIndicator batteryIndicator;
    private NetworkIndicators networkIndicators;
    private MediaControlsWidget mediaControlsWidget;
    private NotificationDisplay notificationDisplay;
    private PhoneCallDisplay phoneCallDisplay;
    private WebView homeScreenWebView;

    private ProjectionModal keyguardModal;

    private GeargrinderServiceConnector connector;
    private IPrivd privd = null;

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        previewMode = getIntent() != null && getIntent().getBooleanExtra(EXTRA_PREVIEW_MODE, false);
        if (previewMode) setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        Log.d(TAG, "onCreate");
        setContentView(R.layout.activity_projection);

        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
            } else {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                                 | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON);
        }
        WindowInsetsControllerCompat windowInsetsController = new WindowInsetsControllerCompat(getWindow(), getWindow().getDecorView());
        windowInsetsController.setSystemBarsBehavior(BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        windowInsetsController.hide(WindowInsetsCompat.Type.displayCutout());
        windowInsetsController.hide(WindowInsetsCompat.Type.systemBars());

        findViewById(R.id.soft_back_button).setOnClickListener(v -> getOnBackPressedDispatcher().onBackPressed());

        AudioManager volumeAudioManager = getSystemService(AudioManager.class);
        View volDown = findViewById(R.id.volume_down_button);
        if (volDown != null && volumeAudioManager != null) {
            volDown.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI));
        }
        View volMute = findViewById(R.id.volume_mute_button);
        if (volMute != null && volumeAudioManager != null) {
            volMute.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI));
        }
        View volUp = findViewById(R.id.volume_up_button);
        if (volUp != null && volumeAudioManager != null) {
            volUp.setOnClickListener(v -> volumeAudioManager.adjustStreamVolume(
                    AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI));
        }

        setupHomeScreenWebView();

        settingsManager = new SettingsManager(this);

        // screen lock
        findViewById(R.id.projection_root).setVisibility(previewMode ? View.VISIBLE : View.GONE);
        keyguardModal = new ProjectionModal(findViewById(R.id.root), true)
                .setTitle(R.string.keyguard_modal_title)
                .setMessage(R.string.keyguard_modal_instructions);
        if (previewMode) keyguardModal.close();

        // binds
        connector = new GeargrinderServiceConnector(TAG, this, this);
        connector.bindPrivdService(BIND_AUTO_CREATE | BIND_IMPORTANT);
        connector.bindPackageService(BIND_AUTO_CREATE | BIND_IMPORTANT);
        connector.bindNotificationService();

        // components
        taskManager = new ProjectionTaskManager(findViewById(R.id.content_frame), settingsManager);
        appDock = new AppDock(findViewById(R.id.app_dock), taskManager, this);
        appDrawer = new AppDrawer(findViewById(R.id.app_drawer), this);
        batteryIndicator = new BatteryIndicator(findViewById(R.id.battery_indicator), settingsManager);
        networkIndicators = new NetworkIndicators(findViewById(R.id.network_indicators));
        mediaControlsWidget = new MediaControlsWidget(findViewById(R.id.media_controls), handler, taskManager, connector::getPackageBinder, settingsManager);
        notificationDisplay = new NotificationDisplay(findViewById(R.id.popup_notification_overlay), findViewById(R.id.notification_drawer), findViewById(R.id.notification_indicator), settingsManager);
        phoneCallDisplay = new PhoneCallDisplay(this, findViewById(R.id.popup_incoming_call_overlay));

        taskManager.registerListener(this);
        setupLiquidGlassAndHomeButton();

        // bind
        makeshiftBind = new MakeshiftBind(this, new ComponentName(this, ProjectionActivity.class), this);

        getOnBackPressedDispatcher().addCallback(new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                if (notificationDisplay.closeNotificationDrawer()) return;
                if (notificationDisplay.dismissPopupNotification()) return;
                if (appDrawer.close()) return;

                ProjectionTask task = taskManager.getActiveTask();
                if (task != null) {
                    if (task.hideSplash()) return;
                    if (task.injectBackButton()) return;
                }

                if (previewMode) { finish(); return; }
                Log.v(TAG, "back button consumed");
            }
        });
    }

    private boolean isHomescreenFocused = true;
    private boolean wheelsMoving = false;
    private NavigationBridge.NavUpdate latestNavUpdate = null;

    private final NavigationBridge.Listener navHudListener = new NavigationBridge.Listener() {
        @Override
        public void onNavigationUpdate(NavigationBridge.NavUpdate update) {
            runOnUiThread(() -> updateTopRightNavHud(update));
        }

        @Override
        public void onNavigationEnded() {
            runOnUiThread(() -> {
                latestNavUpdate = null;
                View card = findViewById(R.id.nav_hud_card);
                if (card != null) card.setVisibility(View.GONE);
                View centerArrow = findViewById(R.id.homescreen_center_turn_arrow);
                if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            });
        }
    };

    private void updateTopRightNavHud(NavigationBridge.NavUpdate update) {
        latestNavUpdate = update;
        View card = findViewById(R.id.nav_hud_card);
        ImageView centerArrow = findViewById(R.id.homescreen_center_turn_arrow);
        if (card == null || update == null) {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            return;
        }

        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);
        TextView distView = card.findViewById(R.id.nav_hud_distance);
        TextView instrView = card.findViewById(R.id.nav_hud_instruction);
        TextView subView = card.findViewById(R.id.nav_hud_subtext);

        boolean hasTurn = (update.turnSide() == 1 || update.turnSide() == 2);
        float scaleX = (update.turnSide() == 2) ? -1f : 1f;

        if (hasTurn && isHomescreenFocused) {
            // Homescreen focused: show big glowing arrow at top-center of car, hide from top-right box
            if (centerArrow != null) {
                centerArrow.setScaleX(scaleX);
                centerArrow.setVisibility(View.VISIBLE);
            }
            if (boxArrow != null) {
                boxArrow.setVisibility(View.GONE);
            }
        } else if (hasTurn) {
            // App focused: hide top-center arrow, show inside top-right box
            if (centerArrow != null) {
                centerArrow.setVisibility(View.GONE);
            }
            if (boxArrow != null) {
                boxArrow.setScaleX(scaleX);
                boxArrow.setVisibility(View.VISIBLE);
            }
        } else {
            if (centerArrow != null) centerArrow.setVisibility(View.GONE);
            if (boxArrow != null) boxArrow.setVisibility(View.GONE);
        }

        if (distView != null) {
            if (update.distanceMeters() > 0 && update.displayDistanceText() != null) {
                String unitStr = switch (update.displayDistanceUnit()) {
                    case 2, 3 -> "km";
                    case 4, 5 -> "mi";
                    case 6 -> "ft";
                    case 7 -> "yd";
                    default -> "m";
                };
                distView.setText(update.displayDistanceText() + " " + unitStr);
                distView.setVisibility(View.VISIBLE);
            } else {
                distView.setVisibility(View.GONE);
            }
        }

        if (instrView != null) {
            String text = (update.instructionText() != null && !update.instructionText().isEmpty())
                    ? update.instructionText()
                    : update.roadName();
            instrView.setText(text != null ? text : "");
        }

        if (subView != null) {
            String sub = update.subText();
            if (sub != null && !sub.isEmpty()) {
                subView.setText(sub);
                subView.setVisibility(View.VISIBLE);
            } else {
                subView.setVisibility(View.GONE);
            }
        }

        card.setVisibility(View.VISIBLE);
    }
    private void setupLiquidGlassAndHomeButton() {
        NavigationBridge.addListener(navHudListener);
        View backdrop = findViewById(R.id.homescreen_backdrop);
        int[] glassIds = new int[] {
                R.id.media_controls,
                R.id.volume_glass_pill,
                R.id.dock_glass_pill,
                R.id.wheel_toggle_glass,
                R.id.nav_hud_card,
                R.id.app_drawer_glass
        };
        for (int id : glassIds) {
            View v = findViewById(id);
            if (v instanceof LiquidGlassView glass) {
                if (backdrop != null) glass.setBackdropSource(backdrop);
                glass.setEnableDynamicBackground(true);
                glass.setEnablePressEffect(true);
                glass.setPressScale(1.06f);
                glass.setElasticity(0.32f);
                glass.setCollectFrameStats(false);
                glass.setEnableSensorHighlight(false);
                glass.setClipChildren(false);
                glass.setClipToPadding(false);
                forwardTouchesToGlass(glass, glass);
            }
        }

        View homeBtn = findViewById(R.id.home_button);
        if (homeBtn != null) {
            homeBtn.setOnClickListener(v -> goToLauncherHome());
        }

        ImageButton wheelBtn = findViewById(R.id.wheel_toggle_button);
        if (wheelBtn != null) {
            wheelBtn.setOnClickListener(v -> {
                wheelsMoving = !wheelsMoving;
                wheelBtn.setAlpha(wheelsMoving ? 1.0f : 0.45f);
                wheelBtn.setColorFilter(wheelsMoving ? Color.parseColor("#7CE4FF") : Color.WHITE);
                if (homeScreenWebView != null) {
                    homeScreenWebView.evaluateJavascript("window.vehicleScene?.setMoving?.(" + wheelsMoving + ")", null);
                }
            });
        }
    }

    private void forwardTouchesToGlass(View view, LiquidGlassView glass) {
        boolean isMediaCard = glass.getId() == R.id.media_controls;
        if (isMediaCard && view == glass) {
            final float[] downPos = new float[2];
            final float swipeThreshold = 48f * getResources().getDisplayMetrics().density;
            glass.setOnTouchListener((v, event) -> {
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    downPos[0] = event.getRawX();
                    downPos[1] = event.getRawY();
                } else if (action == MotionEvent.ACTION_UP) {
                    float dx = event.getRawX() - downPos[0];
                    float dy = event.getRawY() - downPos[1];
                    if (Math.abs(dx) > swipeThreshold && Math.abs(dx) > Math.abs(dy) * 1.3f && mediaControlsWidget != null) {
                        if (dx > 0) {
                            mediaControlsWidget.skipPrevFromSwipe();
                        } else {
                            mediaControlsWidget.skipNextFromSwipe();
                        }
                        return true;
                    }
                }
                return false;
            });
        }
        if (view != glass && (view.isClickable() || view instanceof ImageButton)) {
            final float[] downPos = new float[2];
            final float swipeThreshold = 48f * getResources().getDisplayMetrics().density;
            view.setOnTouchListener((v, event) -> {
                int[] glassLoc = new int[2];
                int[] viewLoc = new int[2];
                glass.getLocationInWindow(glassLoc);
                v.getLocationInWindow(viewLoc);

                MotionEvent copy = MotionEvent.obtain(event);
                copy.offsetLocation(viewLoc[0] - glassLoc[0], viewLoc[1] - glassLoc[1]);
                glass.onTouchEvent(copy);
                copy.recycle();

                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    downPos[0] = event.getRawX();
                    downPos[1] = event.getRawY();
                    if (v instanceof ImageButton) {
                        v.animate().scaleX(1.2f).scaleY(1.2f).setDuration(100).start();
                    }
                } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    if (v instanceof ImageButton) {
                        v.animate().scaleX(1.0f).scaleY(1.0f).setDuration(260)
                                .setInterpolator(new OvershootInterpolator(2.4f)).start();
                    }
                    if (isMediaCard && action == MotionEvent.ACTION_UP && mediaControlsWidget != null) {
                        float dx = event.getRawX() - downPos[0];
                        float dy = event.getRawY() - downPos[1];
                        if (Math.abs(dx) > swipeThreshold && Math.abs(dx) > Math.abs(dy) * 1.3f) {
                            if (dx > 0) {
                                mediaControlsWidget.skipPrevFromSwipe();
                            } else {
                                mediaControlsWidget.skipNextFromSwipe();
                            }
                            return true; // consume swipe so it doesn't also trigger tap-to-open-app
                        }
                    }
                }
                return false;
            });
        }
        if (view instanceof ViewGroup group) {
            for (int i = 0; i < group.getChildCount(); i++) {
                forwardTouchesToGlass(group.getChildAt(i), glass);
            }
        }
    }

    private void setGlassDynamicEnabled(boolean enabled) {
        int[] ids = new int[] {
                R.id.media_controls,
                R.id.volume_glass_pill,
                R.id.dock_glass_pill,
                R.id.wheel_toggle_glass
        };
        for (int id : ids) {
            View v = findViewById(id);
            if (v instanceof LiquidGlassView g) {
                g.setEnableDynamicBackground(enabled);
            }
        }
    }

    private void goToLauncherHome() {
        if (notificationDisplay != null) notificationDisplay.closeNotificationDrawer();
        if (appDrawer != null) appDrawer.close();
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.GONE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.TRANSPARENT);
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);
        View wheelGlass = findViewById(R.id.wheel_toggle_glass);
        if (wheelGlass != null) wheelGlass.setVisibility(View.VISIBLE);
        setGlassDynamicEnabled(true);
        if (homeScreenWebView != null) { homeScreenWebView.onResume(); homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null); }
    }

    private void showAppContentAndHideMediaCard() {
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.VISIBLE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.parseColor("#EB000000"));
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);
        View wheelGlass = findViewById(R.id.wheel_toggle_glass);
        if (wheelGlass != null) wheelGlass.setVisibility(View.GONE);
        setGlassDynamicEnabled(false);
        if (homeScreenWebView != null) { homeScreenWebView.evaluateJavascript("window.vehicleScene?.pause?.()", null); homeScreenWebView.onPause(); }
    }
    @SuppressLint("SetJavaScriptEnabled")
    private void setupHomeScreenWebView() {
        homeScreenWebView = findViewById(R.id.homescreen_webview);
        if (homeScreenWebView == null) return;

        homeScreenWebView.setBackgroundColor(Color.parseColor("#0b0d10"));
        homeScreenWebView.setLayerType(View.LAYER_TYPE_HARDWARE, null);

        WebSettings settings = homeScreenWebView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMediaPlaybackRequiresUserGesture(false);

        WebViewAssetLoader assetLoader = new WebViewAssetLoader.Builder()
                .addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this))
                .build();

        homeScreenWebView.setWebViewClient(new WebViewClient() {
            @Nullable
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return assetLoader.shouldInterceptRequest(request.getUrl());
            }
        });

        homeScreenWebView.loadUrl(HOMESCREEN_URL);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (homeScreenWebView != null) {
            homeScreenWebView.onResume();
            homeScreenWebView.resumeTimers();
            homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null);
        }
    }

    @Override
    protected void onPause() {
        if (homeScreenWebView != null) {
            homeScreenWebView.evaluateJavascript("window.vehicleScene?.pause?.()", null);
            homeScreenWebView.onPause();
            homeScreenWebView.pauseTimers();
        }
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        Log.d(TAG, "onDestroy");
        NavigationBridge.removeListener(navHudListener);

        if (homeScreenWebView != null) {
            homeScreenWebView.destroy();
            homeScreenWebView = null;
        }

        taskManager.unregisterListener(this);
        taskManager.destroy();

        makeshiftBind.destroy();
        connector.destroy();

        appDock.destroy();
        appDrawer.destroy();
        batteryIndicator.destroy();
        networkIndicators.destroy();
        mediaControlsWidget.destroy();
        notificationDisplay.destroy();
        phoneCallDisplay.destroy();
    }

    private boolean focusSearch(int direction) {
        View focus = getCurrentFocus();
        if (focus == null) focus = findViewById(R.id.app_drawer_button);    // TODO: fails in touch focus mode

        View nextFocus = focus.focusSearch(direction);
        if (nextFocus == null) {
            Log.w(TAG, "couldn't find next focus");
            return false;
        }

        return nextFocus.requestFocus();
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent event) {
        boolean handled = switch (keyCode) {
            case KeyEvent.KEYCODE_NAVIGATE_NEXT -> focusSearch(View.FOCUS_FORWARD);
            case KeyEvent.KEYCODE_NAVIGATE_PREVIOUS -> focusSearch(View.FOCUS_BACKWARD);
            default -> false;
        };
        return handled || super.onKeyDown(keyCode, event);
    }

    @Override
    public void onAppSelected(AppRecord app) {
        taskManager.dynamicOpenSingle(app);
    }

    @Override
    public boolean onContentFocus() {
        boolean updated = false;
        updated |= appDrawer.close();
        updated |= notificationDisplay.closeNotificationDrawer();
        return updated;
    }

    @Override
    public void onAppDrawerSelected() {
        appDrawer.toggle();
        notificationDisplay.closeNotificationDrawer();
    }

    @Override
    public void onPrivdServiceConnected(PrivdService.ServiceBinder binder) {
        binder.requestDaemon(ProjectionActivity.this);
    }

    @Override
    public void onPackageServiceConnected(PackageService.ServiceBinder binder) {
        appDrawer.setPackageBinder(binder);
        notificationDisplay.setPackageServiceBinder(binder);
        taskManager.setPackageServiceBinder(binder);
    }

    @Override
    public void onNotificationServiceConnected(NotificationService.ServiceBinder binder) {
        notificationDisplay.setNotificationServiceBinder(binder);
    }

    @Override
    public void onPrivdConnected(IPrivd privd) {
        this.privd = privd;
        taskManager.onPrivdConnected(privd);
    }

    @Override
    public void onPrivdDisconnected() {
        if (isFinishing() || isDestroyed()) return;
        Log.wtf(TAG, "privd connection lost, finishing");
        finish();
    }

    @Override
    public void onPrivdLaunchFailure(UserFriendlyException e) {
        onPrivdDisconnected();
    }

    @Override
    public IBinder onMakeshiftBind(Intent intent) {
        return binder;
    }

    public class ActivityBinder extends Binder {

        public void setMargins(int horizontal, int vertical) {
            runOnUiThread(() -> {
                View root = findViewById(R.id.root);
                root.setPadding(
                        horizontal / 2,
                        vertical / 2,
                        horizontal - horizontal / 2,
                        vertical - vertical / 2
                );
            });
        }

        public void onScreenUnlocked() {
            runOnUiThread(() -> {
                findViewById(R.id.projection_root).setVisibility(View.VISIBLE);
                keyguardModal.close();
            });
        }

    }
}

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
        View miniPrev = findViewById(R.id.mini_skip_prev_button);
        ImageButton miniPlayPause = findViewById(R.id.mini_play_pause_button);
        View miniNext = findViewById(R.id.mini_skip_next_button);
        if (miniPrev != null) miniPrev.setOnClickListener(v -> mediaControlsWidget.skipPrevFromSwipe());
        if (miniPlayPause != null) miniPlayPause.setOnClickListener(v -> mediaControlsWidget.playPauseFromBar());
        if (miniNext != null) miniNext.setOnClickListener(v -> mediaControlsWidget.skipNextFromSwipe());
        mediaControlsWidget.setPlaybackStateListener(isPlaying -> runOnUiThread(() -> {
            if (miniPlayPause != null) {
                miniPlayPause.setImageResource(isPlaying ? R.drawable.pause : R.drawable.play_arrow);
            }
        }));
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
    private boolean isCinemaFullscreen = false;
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

        View cfCheck = findViewById(R.id.content_frame);
        boolean appVisible = (cfCheck != null
                && cfCheck.getVisibility() == View.VISIBLE
                && cfCheck instanceof android.view.ViewGroup vg
                && vg.getChildCount() > 0);
        boolean onLauncher = isHomescreenFocused && !appVisible;

        View contentRow = card.findViewById(R.id.nav_hud_content_row);
        if (contentRow != null) {
            if (onLauncher) {
                contentRow.setBackground(null);
            } else {
                float d = getResources().getDisplayMetrics().density;
                android.graphics.drawable.GradientDrawable glassPill = new android.graphics.drawable.GradientDrawable();
                glassPill.setColor(Color.parseColor("#D90A0C10"));
                glassPill.setCornerRadius(22f * d);
                glassPill.setStroke(Math.max(1, Math.round(1.2f * d)), Color.parseColor("#66FFFFFF"));
                contentRow.setBackground(glassPill);
            }
        }

        android.widget.LinearLayout textCol = card.findViewById(R.id.nav_hud_text_column);
        if (textCol != null) {
            textCol.setGravity(onLauncher ? android.view.Gravity.END : android.view.Gravity.START);
        }

        ImageView boxArrow = card.findViewById(R.id.nav_hud_arrow);
        TextView distView = card.findViewById(R.id.nav_hud_distance);
        TextView instrView = card.findViewById(R.id.nav_hud_instruction);
        TextView subView = card.findViewById(R.id.nav_hud_subtext);

        // Match top-left "VF 7 Sky" sleek big typography on the 3D launcher; keep compact over apps
        if (distView != null) {
            distView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, onLauncher ? 36f : 22f);
            distView.setTypeface(android.graphics.Typeface.create(
                    onLauncher ? "sans-serif-light" : "sans-serif",
                    onLauncher ? android.graphics.Typeface.NORMAL : android.graphics.Typeface.BOLD
            ));
            distView.setLetterSpacing(onLauncher ? -0.02f : 0f);
        }
        int maxTextPx = Math.round((onLauncher ? 320f : 260f) * getResources().getDisplayMetrics().density);
        if (instrView != null) {
            instrView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, onLauncher ? 16f : 14f);
            instrView.setTypeface(android.graphics.Typeface.create(
                    onLauncher ? "sans-serif-light" : "sans-serif",
                    onLauncher ? android.graphics.Typeface.NORMAL : android.graphics.Typeface.BOLD
            ));
            instrView.setMaxWidth(maxTextPx);
            instrView.setMaxLines(2);
            instrView.setEllipsize(android.text.TextUtils.TruncateAt.END);
        }
        if (subView != null) {
            subView.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 12f);
            subView.setTextColor(Color.parseColor(onLauncher ? "#99FFFFFF" : "#B3FFFFFF"));
            subView.setMaxWidth(maxTextPx);
            subView.setMaxLines(1);
            subView.setEllipsize(android.text.TextUtils.TruncateAt.END);
        }

        // On far highway steps (>=1km), Google Maps' notification icon is often a plain straight arrow
        // even when the instruction says "Keep right/left"; use our directional arrow to stay in sync with HUD.
        int mType = update.maneuverType();
        boolean isFarDirectional = update.distanceMeters() >= 1000
                && (mType == 3 || mType == 4 || mType == 5 || mType == 6 || mType == 25 || mType == 26);
        android.graphics.Bitmap turnIcon = isFarDirectional ? null : update.turnIcon();
        if (turnIcon != null) {
            if (onLauncher) {
                if (centerArrow != null) {
                    centerArrow.setImageBitmap(turnIcon);
                    centerArrow.setScaleX(1f);
                    centerArrow.setVisibility(View.VISIBLE);
                }
                if (boxArrow != null) boxArrow.setVisibility(View.GONE);
            } else {
                if (centerArrow != null) centerArrow.setVisibility(View.GONE);
                if (boxArrow != null) {
                    boxArrow.setImageBitmap(turnIcon);
                    boxArrow.setScaleX(1f);
                    boxArrow.setVisibility(View.VISIBLE);
                }
            }
        } else {
            int effectiveTurnSide = update.turnSide();
            if (effectiveTurnSide != 1 && effectiveTurnSide != 2) {
                if (update.maneuverType() == 11) effectiveTurnSide = 1;      // U_TURN_LEFT
                else if (update.maneuverType() == 12) effectiveTurnSide = 2; // U_TURN_RIGHT
            }
            boolean hasTurn = (effectiveTurnSide == 1 || effectiveTurnSide == 2);
            float scaleX = (effectiveTurnSide == 2) ? -1f : 1f;

            if (hasTurn && onLauncher) {
                if (centerArrow != null) {
                    centerArrow.setImageResource(R.drawable.ic_hud_turn_left);
                    centerArrow.setScaleX(scaleX);
                    centerArrow.setVisibility(View.VISIBLE);
                }
                if (boxArrow != null) boxArrow.setVisibility(View.GONE);
            } else if (hasTurn) {
                if (centerArrow != null) centerArrow.setVisibility(View.GONE);
                if (boxArrow != null) {
                    boxArrow.setImageResource(R.drawable.ic_hud_turn_left);
                    boxArrow.setScaleX(scaleX);
                    boxArrow.setVisibility(View.VISIBLE);
                }
            } else {
                if (centerArrow != null) centerArrow.setVisibility(View.GONE);
                if (boxArrow != null) boxArrow.setVisibility(View.GONE);
            }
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
                R.id.floor_color_glass,
                R.id.floor_color_panel,
                R.id.nav_hud_glass_bg,
                R.id.app_drawer_glass,
                R.id.mini_media_glass_pill,
                R.id.fullscreen_toggle_glass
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

        View cf = findViewById(R.id.content_frame);
        if (cf instanceof android.view.ViewGroup cfGroup) {
            cfGroup.setOnHierarchyChangeListener(new android.view.ViewGroup.OnHierarchyChangeListener() {
                @Override
                public void onChildViewAdded(View parent, View child) {
                    showAppContentAndHideMediaCard();
                }

                @Override
                public void onChildViewRemoved(View parent, View child) {
                    if (cfGroup.getChildCount() == 0) {
                        goToLauncherHome();
                    }
                }
            });
        }

        setupFloorColorPicker();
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
        ImageButton fullscreenBtn = findViewById(R.id.fullscreen_toggle_button);
        if (fullscreenBtn != null) {
            fullscreenBtn.setOnClickListener(v -> setCinemaFullscreen(true));
        }

        View exitHandle = findViewById(R.id.fullscreen_exit_handle);
        if (exitHandle != null) {
            exitHandle.setOnClickListener(v -> setCinemaFullscreen(false));
        }
        View exitPill = findViewById(R.id.fullscreen_exit_pill);
        if (exitPill != null) {
            android.graphics.drawable.GradientDrawable pillBg = new android.graphics.drawable.GradientDrawable();
            pillBg.setShape(android.graphics.drawable.GradientDrawable.RECTANGLE);
            pillBg.setCornerRadius(999f);
            pillBg.setColor(Color.parseColor("#99FFFFFF"));
            pillBg.setStroke(1, Color.parseColor("#66000000"));
            exitPill.setBackground(pillBg);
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

    private String selectedFloorColorHex = "#B39598";
    private String activeMediaLightHex = null;
    private String pendingFloorColorHex = "#B39598";
    private final java.util.List<View> floorSwatchViews = new java.util.ArrayList<>();

    private void setupFloorColorPicker() {
        android.content.SharedPreferences prefs = getSharedPreferences("flywheel_prefs", MODE_PRIVATE);
        selectedFloorColorHex = prefs.getString("floor_light_color", "#B39598");
        pendingFloorColorHex = selectedFloorColorHex;

        ImageButton colorBtn = findViewById(R.id.floor_color_button);
        View panel = findViewById(R.id.floor_color_panel);
        android.widget.LinearLayout row1 = findViewById(R.id.floor_color_row_1);
        android.widget.LinearLayout row2 = findViewById(R.id.floor_color_row_2);
        TextView cancelBtn = findViewById(R.id.floor_color_cancel);
        TextView okBtn = findViewById(R.id.floor_color_ok);

        if (colorBtn != null) {
            colorBtn.setColorFilter("#000000".equalsIgnoreCase(selectedFloorColorHex) ? Color.WHITE : Color.parseColor(selectedFloorColorHex));
            colorBtn.setOnClickListener(v -> {
                if (panel == null) return;
                if (panel.getVisibility() == View.VISIBLE) {
                    panel.setVisibility(View.GONE);
                } else {
                    pendingFloorColorHex = selectedFloorColorHex;
                    updateFloorSwatchHighlights();
                    panel.setVisibility(View.VISIBLE);
                    panel.bringToFront();
                }
            });
        }

        if (cancelBtn != null) {
            android.graphics.drawable.GradientDrawable cancelBg = new android.graphics.drawable.GradientDrawable();
            cancelBg.setColor(Color.parseColor("#33FFFFFF"));
            cancelBg.setCornerRadius(40f);
            cancelBtn.setBackground(cancelBg);
            cancelBtn.setOnClickListener(v -> {
                if (panel != null) panel.setVisibility(View.GONE);
            });
        }

        if (okBtn != null) {
            android.graphics.drawable.GradientDrawable okBg = new android.graphics.drawable.GradientDrawable();
            okBg.setColor(Color.WHITE);
            okBg.setCornerRadius(40f);
            okBtn.setBackground(okBg);
            okBtn.setOnClickListener(v -> {
                selectedFloorColorHex = pendingFloorColorHex;
                prefs.edit().putString("floor_light_color", selectedFloorColorHex).apply();
                if (colorBtn != null) {
                    colorBtn.setColorFilter("#000000".equalsIgnoreCase(selectedFloorColorHex) ? Color.WHITE : Color.parseColor(selectedFloorColorHex));
                }
                applyFloorLightColorToWebView(selectedFloorColorHex);
                if (panel != null) panel.setVisibility(View.GONE);
            });
        }

        if (row1 != null && row2 != null) {
            row1.removeAllViews();
            row2.removeAllViews();
            floorSwatchViews.clear();
            String[] colors = new String[] {
                    "#B39598", "#E8EEF5", "#00E5FF", "#2979FF", "#9C27B0",
                    "#FF1744", "#FFAB00", "#00E676", "#FF4081", "#000000"
            };
            float density = getResources().getDisplayMetrics().density;
            int sizePx = Math.round(38 * density);
            int marginPx = Math.round(7 * density);
            for (int i = 0; i < colors.length; i++) {
                final String hex = colors[i];
                View swatch = new View(this);
                swatch.setTag(hex);
                android.widget.LinearLayout.LayoutParams lp = new android.widget.LinearLayout.LayoutParams(sizePx, sizePx);
                lp.setMargins(marginPx, 0, marginPx, 0);
                swatch.setLayoutParams(lp);
                swatch.setClickable(true);
                swatch.setFocusable(true);
                swatch.setOnClickListener(v -> {
                    pendingFloorColorHex = hex;
                    updateFloorSwatchHighlights();
                });
                floorSwatchViews.add(swatch);
                if (i < 5) row1.addView(swatch); else row2.addView(swatch);
            }
            updateFloorSwatchHighlights();
        }

        // Re-apply saved floor light color once the 3D scene finishes loading
        if (homeScreenWebView != null) {
            homeScreenWebView.postDelayed(() -> {
                applyEffectiveFloorLightColor();
                applyLauncherClockConfigToWebView();
            }, 1800);
            homeScreenWebView.postDelayed(() -> {
                applyEffectiveFloorLightColor();
                applyLauncherClockConfigToWebView();
            }, 4000);
        }
    }

    private void updateFloorSwatchHighlights() {
        float density = getResources().getDisplayMetrics().density;
        int selectedStroke = Math.round(3 * density);
        int normalStroke = Math.round(1 * density);
        for (View swatch : floorSwatchViews) {
            String hex = String.valueOf(swatch.getTag());
            boolean isSelected = hex.equalsIgnoreCase(pendingFloorColorHex);
            android.graphics.drawable.GradientDrawable bg = new android.graphics.drawable.GradientDrawable();
            bg.setShape(android.graphics.drawable.GradientDrawable.OVAL);
            bg.setColor(Color.parseColor(hex));
            bg.setStroke(isSelected ? selectedStroke : normalStroke, isSelected ? Color.WHITE : Color.parseColor("#66FFFFFF"));
            swatch.setBackground(bg);
            swatch.setScaleX(isSelected ? 1.15f : 1.0f);
            swatch.setScaleY(isSelected ? 1.15f : 1.0f);
        }
    }

    public void setDynamicMediaLightColor(String hex) {
        activeMediaLightHex = hex;
        applyEffectiveFloorLightColor();
    }

    private void applyEffectiveFloorLightColor() {
        String effective = (activeMediaLightHex != null && !activeMediaLightHex.isEmpty())
                ? activeMediaLightHex
                : selectedFloorColorHex;
        applyFloorLightColorToWebView(effective);
    }

    private void applyFloorLightColorToWebView(String hex) {
        // Never poke a paused/hidden home WebView while an app (e.g. RVX Music) is in foreground
        if (homeScreenWebView != null && isHomescreenFocused) {
            homeScreenWebView.evaluateJavascript("window.setFloorLightColor?.('" + hex + "')", null);
        }
    }

    private void applyLauncherClockConfigToWebView() {
        if (homeScreenWebView == null || settingsManager == null) return;
        float scale = settingsManager.getLauncherClockSizePercent() / 100f;
        int offsetX = settingsManager.getLauncherClockOffsetX();
        int offsetY = settingsManager.getLauncherClockOffsetY();
        String js = String.format(java.util.Locale.US,
                "window.setBackdropClockConfig?.(%.2f, %d, %d)", scale, offsetX, offsetY);
        homeScreenWebView.evaluateJavascript(js, null);
    }

    private void setGlassDynamicEnabled(boolean enabled) {
        int[] ids = new int[] {
                R.id.media_controls,
                R.id.volume_glass_pill,
                R.id.dock_glass_pill,
                R.id.wheel_toggle_glass,
                R.id.floor_color_glass,
                R.id.floor_color_panel,
                R.id.mini_media_glass_pill,
                R.id.fullscreen_toggle_glass
        };
        for (int id : ids) {
            View v = findViewById(id);
            if (v instanceof LiquidGlassView g) {
                g.setEnableDynamicBackground(enabled);
            }
        }
    }

    private void goToLauncherHome() {
        isHomescreenFocused = true;
        if (notificationDisplay != null) notificationDisplay.closeNotificationDrawer();
        if (appDrawer != null) appDrawer.close();
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.GONE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.TRANSPARENT);
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(true);
        View wheelGlass = findViewById(R.id.wheel_toggle_glass);
        if (wheelGlass != null) wheelGlass.setVisibility(View.VISIBLE);
        View floorColorGlass = findViewById(R.id.floor_color_glass);
        if (floorColorGlass != null) floorColorGlass.setVisibility(View.VISIBLE);
        setGlassDynamicEnabled(true);
        if (homeScreenWebView != null) {
            homeScreenWebView.onResume();
            homeScreenWebView.requestFocus();
            homeScreenWebView.requestFocusFromTouch();
            homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null);
            homeScreenWebView.postDelayed(() -> {
                if (homeScreenWebView != null && isHomescreenFocused) {
                    homeScreenWebView.evaluateJavascript("window.vehicleScene?.resume?.()", null);
                }
            }, 150);
        }
        if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);
        if (isCinemaFullscreen) setCinemaFullscreen(false);
        View miniMediaGlass = findViewById(R.id.mini_media_glass_pill);
        if (miniMediaGlass != null) miniMediaGlass.setVisibility(View.GONE);
        View fullscreenGlass = findViewById(R.id.fullscreen_toggle_glass);
        if (fullscreenGlass != null) fullscreenGlass.setVisibility(View.GONE);
    }



    public void showAppContentAndHideMediaCard() {
        isHomescreenFocused = false;
        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null) contentFrame.setVisibility(View.VISIBLE);
        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) taskbar.setBackgroundColor(Color.parseColor("#EB000000"));
        if (mediaControlsWidget != null) mediaControlsWidget.setLauncherVisible(false);
        View wheelGlass = findViewById(R.id.wheel_toggle_glass);
        if (wheelGlass != null) wheelGlass.setVisibility(View.GONE);
        View floorColorGlass = findViewById(R.id.floor_color_glass);
        if (floorColorGlass != null) floorColorGlass.setVisibility(View.GONE);
        View floorColorPanel = findViewById(R.id.floor_color_panel);
        if (floorColorPanel != null) floorColorPanel.setVisibility(View.GONE);
        setGlassDynamicEnabled(false);
        if (homeScreenWebView != null) {
            homeScreenWebView.evaluateJavascript("window.vehicleScene?.pause?.()", null);
            homeScreenWebView.onPause();
        }
        if (latestNavUpdate != null) updateTopRightNavHud(latestNavUpdate);
        View miniMediaGlass = findViewById(R.id.mini_media_glass_pill);
        if (miniMediaGlass != null) miniMediaGlass.setVisibility(View.VISIBLE);
        View fullscreenGlass = findViewById(R.id.fullscreen_toggle_glass);
        if (fullscreenGlass != null) fullscreenGlass.setVisibility(View.VISIBLE);
    }

    private void setCinemaFullscreen(boolean enabled) {
        if (isCinemaFullscreen == enabled) return;
        isCinemaFullscreen = enabled;

        View contentFrame = findViewById(R.id.content_frame);
        if (contentFrame != null && contentFrame.getLayoutParams() instanceof ViewGroup.MarginLayoutParams lp) {
            int bottomMarginPx = enabled
                    ? 0
                    : Math.round(72f * getResources().getDisplayMetrics().density);
            if (lp.bottomMargin != bottomMarginPx) {
                lp.bottomMargin = bottomMarginPx;
                contentFrame.setLayoutParams(lp);
            }
        }

        View taskbar = findViewById(R.id.bottom_taskbar);
        if (taskbar != null) {
            taskbar.setVisibility(enabled ? View.GONE : View.VISIBLE);
        }

        View exitHandle = findViewById(R.id.fullscreen_exit_handle);
        if (exitHandle != null) {
            exitHandle.setVisibility(enabled ? View.VISIBLE : View.GONE);
            if (enabled) exitHandle.bringToFront();
        }

        View navHud = findViewById(R.id.nav_hud_card);
        if (enabled) {
            if (navHud != null) navHud.setVisibility(View.GONE);
        } else if (latestNavUpdate != null) {
            updateTopRightNavHud(latestNavUpdate);
        }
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

            @Override
            public void onPageFinished(WebView view, String url) {
                super.onPageFinished(view, url);
                applyLauncherClockConfigToWebView();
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
            applyLauncherClockConfigToWebView();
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
            if (homeScreenWebView.getParent() instanceof android.view.ViewGroup p) p.removeView(homeScreenWebView); homeScreenWebView.onPause(); homeScreenWebView.destroy();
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
        showAppContentAndHideMediaCard();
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

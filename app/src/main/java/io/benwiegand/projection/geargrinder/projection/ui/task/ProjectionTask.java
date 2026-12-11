package io.benwiegand.projection.geargrinder.projection.ui.task;

import static io.benwiegand.projection.geargrinder.util.UiUtil.errorDialog;

import android.annotation.SuppressLint;
import android.content.ComponentName;
import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.InputEvent;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

import androidx.appcompat.app.AlertDialog;

import java.util.ArrayList;
import java.util.List;

import io.benwiegand.projection.geargrinder.R;
import io.benwiegand.projection.geargrinder.exception.UserFriendlyException;
import io.benwiegand.projection.geargrinder.pm.AppRecord;
import io.benwiegand.projection.geargrinder.projection.ui.VirtualActivity;
import io.benwiegand.projection.geargrinder.projection.ui.preset.ButtonPreset;
import io.benwiegand.projection.geargrinder.util.UiUtil;

public class ProjectionTask {
    public static final LinearLayout.LayoutParams SPLIT_SCREEN_LAYOUT_PARAMS = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.MATCH_PARENT, 1);

    // TODO: make this configurable
    private static final int MAX_SPLIT_SCREEN = 3;
    private static final float MIN_PANE_FRACTION = 0.30f;
    private static final float CENTER_SNAP_THRESHOLD = 0.025f;

    private final List<VirtualActivity> activities = new ArrayList<>();
    private final List<Float> paneWeights = new ArrayList<>();
    private final ViewGroup rootView;
    private final LinearLayout splitScreenLayout;
    private View dragGuideView;
    private boolean attached = false;

    private final FocusTracker focusTracker;
    private final ProjectionTaskSplash splash;

    private final ProjectionTaskManager taskManager;

    ProjectionTask(ViewGroup rootView, ProjectionTaskManager taskManager, VirtualActivity... initialActivities) {
        if (initialActivities.length < 1) throw new IllegalArgumentException("workspace must contain at least 1 activity");
        this.rootView = rootView;
        this.taskManager = taskManager;
        splitScreenLayout = rootView.findViewById(R.id.split_screen_layout);

        focusTracker = new FocusTracker(initialActivities[0]);

        splash = new ProjectionTaskSplash(rootView.findViewById(R.id.projection_task_splash));

        splash.setVirtualActivityContextButtonGenerator(activity -> new ButtonPreset[] {
                new ButtonPreset(R.string.close_button, R.drawable.small_x, v -> {
                    removeActivity(activity);
                    splash.hide();
                }),
                new ButtonPreset(R.string.relaunch_button, android.R.drawable.ic_popup_sync, v -> relaunchActivity(activity)),
        });

        for (VirtualActivity activity : initialActivities) {
            activities.add(activity);
            paneWeights.add(1f);
            splash.addVirtualActivity(activity);
            activity.registerFocusTracker(focusTracker);
        }

        rootView.findViewById(R.id.cancel_button).setOnClickListener(v -> splash.hide());

        updateContextButtons();
        updateFocusIndicators();
    }

    public Context getContext() {
        return rootView.getContext();
    }

    private ViewGroup getRootView() {
        return rootView;
    }

    public void toggleSplash() {
        splash.toggle();
    }

    public boolean hideSplash() {
        return splash.hide(true);
    }

    public AlertDialog createAddSplitScreenDialog() {
        List<AppRecord> appRecords = new ArrayList<>();
        taskManager.getOrderedVirtualActivities().stream()
                .filter(va -> !activities.contains(va))
                .map(VirtualActivity::getAppRecord)
                .forEach(appRecords::add);

        AlertDialog dialog = UiUtil.createAppRecordPickerDialog(getContext(), R.string.add_split_screen_title, appRecords, app -> {
            addActivity(taskManager.getOrCreateVirtualActivity(app));
            taskManager.removeSingle(app);
        });
        dialog.setOnDismissListener(d -> splash.hide());
        return dialog;
    }

    private void updateContextButtons() {
        ButtonPreset addSplitScreenButton = new ButtonPreset(R.string.launch_split_screen, R.drawable.small_plus, v -> createAddSplitScreenDialog().show());
        if (activityCount() >= MAX_SPLIT_SCREEN) {
            splash.inflateButtons();
        } else {
            splash.inflateButtons(addSplitScreenButton);
        }
    }

    private void updateFocusIndicators() {
        focusTracker.updateIndicators(activities);

        for (VirtualActivity activity : activities) activity
                .getFocusIndicatorView()
                .setVisibility(activityCount() > 1 ? View.VISIBLE : View.GONE);
    }

    private void onUpdated() {
        taskManager.onTaskUpdated(this);
        updateContextButtons();
        updateFocusIndicators();
    }

    private boolean isHorizontal() {
        return splitScreenLayout.getOrientation() == LinearLayout.HORIZONTAL;
    }

    private int dp(int value) {
        return Math.round(value * getContext().getResources().getDisplayMetrics().density);
    }

    private LinearLayout.LayoutParams createPaneLayoutParams(float weight) {
        if (isHorizontal()) {
            return new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, weight);
        } else {
            return new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, weight);
        }
    }

    private void ensureEqualWeights() {
        paneWeights.clear();
        for (int i = 0; i < activities.size(); i++) {
            paneWeights.add(1f);
        }
    }

//    private void syncPaneWeightsToViews() {
//        for (int i = 0; i < activities.size(); i++) {
//            float weight = (i < paneWeights.size()) ? paneWeights.get(i) : 1f;
//            View v = activities.get(i).getRootView();
//            v.setLayoutParams(createPaneLayoutParams(weight));
//        }
//        splitScreenLayout.requestLayout();
//    }
    private void syncPaneWeightsToViews() {
        for (int i = 0; i < activities.size(); i++) {
            float weight = (i < paneWeights.size()) ? paneWeights.get(i) : 1f;
            View v = activities.get(i).getRootView();
            ViewGroup.LayoutParams rawLp = v.getLayoutParams();
            if (rawLp instanceof LinearLayout.LayoutParams lp) {
                lp.weight = weight;
                v.setLayoutParams(lp);
            } else {
                v.setLayoutParams(createPaneLayoutParams(weight));
            }
        }
        splitScreenLayout.requestLayout();
    }

    private void ensureDragGuideView() {
        if (dragGuideView != null) return;
        dragGuideView = new View(getContext());
        dragGuideView.setBackgroundColor(Color.parseColor("#CCFFFFFF"));
        dragGuideView.setVisibility(View.GONE);
        dragGuideView.setZ(32f);
        rootView.addView(dragGuideView);
    }

    private void showDragGuide(float centerPos) {
        ensureDragGuideView();
        int thickness = dp(3);
        FrameLayout.LayoutParams lp;
        if (isHorizontal()) {
            lp = new FrameLayout.LayoutParams(thickness, ViewGroup.LayoutParams.MATCH_PARENT);
            dragGuideView.setLayoutParams(lp);
            dragGuideView.setTranslationX(centerPos - thickness / 2f);
            dragGuideView.setTranslationY(0f);
        } else {
            lp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, thickness);
            dragGuideView.setLayoutParams(lp);
            dragGuideView.setTranslationX(0f);
            dragGuideView.setTranslationY(centerPos - thickness / 2f);
        }
        dragGuideView.setVisibility(View.VISIBLE);
    }

    private void hideDragGuide() {
        if (dragGuideView != null) {
            dragGuideView.setVisibility(View.GONE);
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private View createSplitDivider(int leftIdx) {
        boolean horizontal = isHorizontal();
        FrameLayout handleContainer = new FrameLayout(getContext());
        handleContainer.setBackgroundColor(Color.parseColor("#CC0A0C10"));
        LinearLayout.LayoutParams containerLp = horizontal
                ? new LinearLayout.LayoutParams(dp(14), LinearLayout.LayoutParams.MATCH_PARENT)
                : new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(14));
        handleContainer.setLayoutParams(containerLp);

        View pill = new View(getContext());
        GradientDrawable pillBg = new GradientDrawable();
        pillBg.setColor(Color.parseColor("#99FFFFFF"));
        pillBg.setCornerRadius(dp(4));
        pill.setBackground(pillBg);

        FrameLayout.LayoutParams pillLp = horizontal
                ? new FrameLayout.LayoutParams(dp(4), dp(48), Gravity.CENTER)
                : new FrameLayout.LayoutParams(dp(48), dp(4), Gravity.CENTER);
        handleContainer.addView(pill, pillLp);

        handleContainer.setOnTouchListener(new View.OnTouchListener() {
            private float startRawPos;
            private float startLeftSize;
            private float combinedSize;
            private float combinedWeight;
            private float dividerStartCenter;
            private float clampedDelta;
            private long lastTapTime = 0L;

            @Override
            public boolean onTouch(View v, MotionEvent event) {
                int rightIdx = leftIdx + 1;
                if (leftIdx < 0 || rightIdx >= activities.size()) return false;

                boolean horiz = isHorizontal();
                View leftView = activities.get(leftIdx).getRootView();
                View rightView = activities.get(rightIdx).getRootView();

                switch (event.getActionMasked()) {
                    case MotionEvent.ACTION_DOWN -> {
                        v.getParent().requestDisallowInterceptTouchEvent(true);
                        startRawPos = horiz ? event.getRawX() : event.getRawY();
                        startLeftSize = horiz ? leftView.getWidth() : leftView.getHeight();
                        float startRightSize = horiz ? rightView.getWidth() : rightView.getHeight();
                        combinedSize = startLeftSize + startRightSize;
                        combinedWeight = paneWeights.get(leftIdx) + paneWeights.get(rightIdx);
                        dividerStartCenter = horiz
                                ? (v.getLeft() + v.getWidth() * 0.5f)
                                : (v.getTop() + v.getHeight() * 0.5f);
                        clampedDelta = 0f;
                        pillBg.setColor(Color.WHITE);
                        showDragGuide(dividerStartCenter);
                        return true;
                    }
                    case MotionEvent.ACTION_MOVE -> {
                        if (combinedSize <= 0f) return true;
                        float delta = (horiz ? event.getRawX() : event.getRawY()) - startRawPos;
                        float minSize = combinedSize * MIN_PANE_FRACTION;
                        float maxSize = combinedSize * (1f - MIN_PANE_FRACTION);
                        float newLeft = Math.max(minSize, Math.min(maxSize, startLeftSize + delta));
                        clampedDelta = newLeft - startLeftSize;
                        showDragGuide(dividerStartCenter + clampedDelta);
                        return true;
                    }
                    case MotionEvent.ACTION_UP -> {
                        pillBg.setColor(Color.parseColor("#99FFFFFF"));
                        hideDragGuide();

                        if (Math.abs(clampedDelta) <= dp(4)) {
                            long now = SystemClock.uptimeMillis();
                            if (now - lastTapTime < 350L) {
                                // Double-tap handle resets pair back to 50/50
                                paneWeights.set(leftIdx, combinedWeight * 0.5f);
                                paneWeights.set(rightIdx, combinedWeight * 0.5f);
                                syncPaneWeightsToViews();
                                lastTapTime = 0L;
                            } else {
                                lastTapTime = now;
                            }
                            return true;
                        }

                        if (combinedSize > 0f) {
                            float fraction = (startLeftSize + clampedDelta) / combinedSize;
                            if (Math.abs(fraction - 0.5f) < CENTER_SNAP_THRESHOLD) {
                                fraction = 0.5f;
                            }
                            paneWeights.set(leftIdx, combinedWeight * fraction);
                            paneWeights.set(rightIdx, combinedWeight * (1f - fraction));
                            syncPaneWeightsToViews();
                        }
                        return true;
                    }
                    case MotionEvent.ACTION_CANCEL -> {
                        pillBg.setColor(Color.parseColor("#99FFFFFF"));
                        hideDragGuide();
                        return true;
                    }
                }
                return false;
            }
        });

        return handleContainer;
    }

    private void rebuildSplitScreenViews() {
        splitScreenLayout.removeAllViews();
        if (paneWeights.size() != activities.size()) {
            ensureEqualWeights();
        }
        for (int i = 0; i < activities.size(); i++) {
            if (i > 0) {
                splitScreenLayout.addView(createSplitDivider(i - 1));
            }
            splitScreenLayout.addView(activities.get(i).getRootView(), createPaneLayoutParams(paneWeights.get(i)));
        }
    }

    private void attachVirtualActivities() {
        assert splitScreenLayout.getChildCount() == 0;
        attached = true;
        rebuildSplitScreenViews();
    }

    private void detachVirtualActivities() {
        attached = false;
        hideDragGuide();
        splitScreenLayout.removeAllViews();
        splash.hide(false);
    }

    public void attach(ViewGroup contentFrame) {
        contentFrame.removeAllViews();
        attachVirtualActivities();
        contentFrame.addView(getRootView());
        updateFocusIndicators();
    }

    public void detach(ViewGroup contentFrame) {
        contentFrame.removeAllViews();
        detachVirtualActivities();
    }

    public int activityCount() {
        return activities.size();
    }

    public boolean contains(ComponentName componentName) {
        for (VirtualActivity activity : activities) {
            if (!activity.getComponentName().equals(componentName)) continue;
            return true;
        }
        return false;
    }

    public boolean contains(AppRecord app) {
        return contains(app.launchComponent());
    }

    boolean contains(VirtualActivity activity) {
        return activities.contains(activity);
    }

    public AppRecord[] getAppRecords() {
        AppRecord[] appRecords = new AppRecord[activities.size()];
        for (int i = 0; i < appRecords.length; i++)
            appRecords[i] = activities.get(i).getAppRecord();
        return appRecords;
    }

    public List<VirtualActivity> getVirtualActivities() {
        return List.copyOf(activities);
    }

    void addActivity(VirtualActivity activity, int index) {
        if (activities.contains(activity)) throw new IllegalArgumentException("activity already in workspace");
        activities.add(index, activity);
        ensureEqualWeights();
        if (attached) rebuildSplitScreenViews();
        splash.addVirtualActivity(activity, index);
        activity.registerFocusTracker(focusTracker);
        onUpdated();
    }

    void addActivity(VirtualActivity activity) {
        addActivity(activity, activities.size());
    }

    void removeActivity(VirtualActivity activity) {
        if (!activities.contains(activity)) return;
        activities.remove(activity);
        ensureEqualWeights();
        if (attached) rebuildSplitScreenViews();
        splash.removeVirtualActivity(activity);
        activity.unregisterFocusTracker(focusTracker);
        onUpdated();
        taskManager.destroyVirtualActivityIfUnused(activity);
    }

    private void relaunchActivity(VirtualActivity activity) {
        try {
            activity.launch(true);
            splash.hide();
        } catch (UserFriendlyException e) {
            errorDialog(getContext(), e)
                    .setNeutralButton(R.string.cancel_button, null)
                    .setPositiveButton(R.string.relaunch_button, (d, i) -> relaunchActivity(activity))
                    .show();
        }
    }

    public boolean injectInputEvent(InputEvent event) {
        VirtualActivity activity = focusTracker.getFocus();
        assert activities.contains(activity);
        assert attached;
        return activity.injectInputEvent(event);
    }

    public boolean injectBackButton() {
        long timestamp = SystemClock.uptimeMillis();
        boolean result = injectInputEvent(new KeyEvent(timestamp, timestamp, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_BACK, 0));
        result |= injectInputEvent(new KeyEvent(timestamp, timestamp, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK, 0));
        return result;
    }

}
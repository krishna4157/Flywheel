package io.benwiegand.projection.geargrinder;
import io.benwiegand.projection.geargrinder.projection.video.CampCastServer;
import io.benwiegand.projection.geargrinder.util.DebugLogRecorder;
import android.widget.Toast;

import static io.benwiegand.projection.geargrinder.settings.SettingsManager.LIABILITY_AGREEMENT_VERSION_CURRENT;
import static io.benwiegand.projection.geargrinder.settings.SettingsManager.SETUP_VERSION_CURRENT;

import android.content.Intent;
import android.os.Bundle;
import android.util.Log;
import android.view.Menu;
import android.view.MenuItem;

import androidx.activity.EdgeToEdge;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AlertDialog;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

import java.util.Map;

import io.benwiegand.projection.geargrinder.permission.PermissionEntry;
import io.benwiegand.projection.geargrinder.permission.PermissionRequirements;
import io.benwiegand.projection.geargrinder.settings.SettingsManager;

public class MainActivity extends AppCompatActivity {
    private static final int MENU_TOGGLE_LOGGING_ID = 9002;
    private static final int MENU_TOGGLE_CAMP_CAST_ID = 9003;

    private void toggleCampCast() {
        if (!io.benwiegand.projection.geargrinder.projection.video.CampCastServer.isRunning()) {
            try {
                io.benwiegand.projection.geargrinder.projection.video.CampCastServer.start();
                java.util.List<String> urls = io.benwiegand.projection.geargrinder.projection.video.CampCastServer.getCandidateUrls();
                String msg = urls.isEmpty()
                        ? "Server running on port 8765 (connect Wi-Fi/Hotspot to see IP)"
                        : "Open in VF7 Browser:\n\n" + String.join("\n", urls);
                new androidx.appcompat.app.AlertDialog.Builder(this)
                        .setTitle("Camp Cast Active")
                        .setMessage(msg)
                        .setPositiveButton("OK", null)
                        .show();
            } catch (Exception e) {
                Toast.makeText(this, "Camp Cast failed: " + e.getMessage(), Toast.LENGTH_LONG).show();
            }
        } else {
            io.benwiegand.projection.geargrinder.projection.video.CampCastServer.stop();
            Toast.makeText(this, "Camp Cast stopped", Toast.LENGTH_SHORT).show();
        }
        invalidateOptionsMenu();
    }
    private void toggleDebugLogging() {
        if (!DebugLogRecorder.isRecording()) {
            String name = DebugLogRecorder.start(this);
            Toast.makeText(this, "Logging started (" + name + ")", Toast.LENGTH_SHORT).show();
        } else {
            String savedPath = DebugLogRecorder.stopAndSave(this);
            Toast.makeText(this, savedPath != null
                    ? "Log saved to " + savedPath
                    : "Failed to save log", Toast.LENGTH_LONG).show();
        }
        invalidateOptionsMenu();
    }
    private static final int MENU_SHOW_LAUNCHER_ID = 9001;

    private void openLauncherPreview() {
        Intent intent = new Intent(this, ProjectionActivity.class);
        intent.putExtra(ProjectionActivity.EXTRA_PREVIEW_MODE, true);
        startActivity(intent);
    }
    private static final String TAG = MainActivity.class.getSimpleName();

    private SettingsManager settingsManager;

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
        setContentView(R.layout.activity_main);
        setSupportActionBar(findViewById(R.id.action_bar));
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.root), (v, insets) -> {
            Insets systemBars = insets.getInsets(WindowInsetsCompat.Type.systemBars());
            v.setPadding(systemBars.left, systemBars.top, systemBars.right, systemBars.bottom);
            return insets;
        });

        settingsManager = new SettingsManager(this);
    }

    @Override
    protected void onResume() {
        super.onResume();
        int setupVersion = settingsManager.getSetupVersion();
        if (setupVersion != SETUP_VERSION_CURRENT) {
            Log.i(TAG, "setup version (" + setupVersion + ") != current (" + SETUP_VERSION_CURRENT + "), running setup");
            startActivity(new Intent(this, SetupActivity.class));
            finish();
            return;
        }

        int liabilityVersion = settingsManager.getLiabilityAgreementVersion();
        if (liabilityVersion != LIABILITY_AGREEMENT_VERSION_CURRENT) {
            Log.i(TAG, "liability agreement version (" + setupVersion + ") != current (" + SETUP_VERSION_CURRENT + ")");
            new AlertDialog.Builder(this)
                    .setTitle(R.string.liability_disclaimer_title)
                    .setMessage(R.string.liability_disclaimer_updated_dialog_message)
                    .setPositiveButton(R.string.view_disclaimer_button, (d, i) ->
                            startActivity(new Intent(this, LiabilityDisclaimerActivity.class)))
                    .setCancelable(false)
                    .show();
        }

        checkPermissions();
    }

    @Override
    public boolean onCreateOptionsMenu(Menu menu) {
        menu.add(Menu.NONE, MENU_TOGGLE_LOGGING_ID, Menu.NONE, DebugLogRecorder.isRecording() ? "Stop Logging" : "Start Logging").setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);
        menu.add(Menu.NONE, MENU_SHOW_LAUNCHER_ID, Menu.NONE, "Show Launcher").setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);
        menu.add(Menu.NONE, MENU_TOGGLE_CAMP_CAST_ID, Menu.NONE, CampCastServer.isRunning() ? "Stop Camp Cast" : "Start Camp Cast").setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);
        getMenuInflater().inflate(R.menu.menu_main, menu);
        return super.onCreateOptionsMenu(menu);
    }

    @Override
    public boolean onOptionsItemSelected(@NonNull MenuItem item) {
        if (item.getItemId() == MENU_TOGGLE_LOGGING_ID) { toggleDebugLogging(); return true; }
        if (item.getItemId() == MENU_SHOW_LAUNCHER_ID) { openLauncherPreview(); return true; }
        if (item.getItemId() == MENU_TOGGLE_CAMP_CAST_ID) { toggleCampCast(); return true; }

        Map<Integer, Runnable> actionMap = Map.of(
                R.id.manage_permissions_button, () ->
                        startActivity(new Intent(this, PermissionGrantActivity.class)),
                R.id.settings_button, () ->
                        startActivity(new Intent(this, SettingsActivity.class)),
                R.id.liability_agreement_button, () ->
                        startActivity(new Intent(this, LiabilityDisclaimerActivity.class)),
                R.id.about_button, () ->
                        startActivity(new Intent(this, AboutActivity.class)),
                R.id.debug_button, () ->
                        startActivity(new Intent(this, DebugActivity.class))
        );
        Runnable action = actionMap.get(item.getItemId());
        if (action == null) return false;
        action.run();
        return true;
    }

    private void checkPermissions() {
        SettingsManager settingsManager = new SettingsManager(this);
        for (PermissionEntry entry : PermissionRequirements.PERMISSION_ENTRIES) {
            if (!entry.usedByConfiguration().apply(settingsManager)) continue;
            if (!entry.requiredByConfiguration().apply(settingsManager)) continue;
            if (entry.check() == null || entry.check().apply(this)) continue;

            new AlertDialog.Builder(this)
                    .setTitle(R.string.missing_required_permissions_dialog_title)
                    .setMessage(R.string.missing_required_permissions_dialog_message)
                    .setPositiveButton(R.string.manage_permissions_button, (d, i) ->
                            startActivity(new Intent(this, PermissionGrantActivity.class)))
                    .setNeutralButton(R.string.not_now_button, null)
                    .show();

            break;
        }
    }
}

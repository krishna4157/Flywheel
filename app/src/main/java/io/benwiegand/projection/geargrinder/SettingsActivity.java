package io.benwiegand.projection.geargrinder;

import android.os.Bundle;
import android.util.Log;

import androidx.activity.EdgeToEdge;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.fragment.app.Fragment;
import androidx.fragment.app.FragmentTransaction;
import androidx.preference.Preference;
import androidx.preference.PreferenceFragmentCompat;

import io.benwiegand.projection.geargrinder.settings.ui.fragment.MainPreferenceFragment;

public class SettingsActivity extends AppCompatActivity implements PreferenceFragmentCompat.OnPreferenceStartFragmentCallback {
    private static final String TAG = SettingsActivity.class.getSimpleName();

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
        setContentView(R.layout.activity_settings);
        setSupportActionBar(findViewById(R.id.action_bar));
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.root), (v, insets) -> {
            Insets systemBars = insets.getInsets(WindowInsetsCompat.Type.systemBars());
            v.setPadding(systemBars.left, systemBars.top, systemBars.right, systemBars.bottom);
            return insets;
        });

        if (getSupportActionBar() != null)
            getSupportActionBar().setDisplayHomeAsUpEnabled(true);

        getSupportFragmentManager().registerFragmentLifecycleCallbacks(
                new androidx.fragment.app.FragmentManager.FragmentLifecycleCallbacks() {
                    @Override
                    public void onFragmentViewCreated(@NonNull androidx.fragment.app.FragmentManager fm,
                                                      @NonNull Fragment f,
                                                      @NonNull android.view.View v,
                                                      @Nullable Bundle savedInstanceState) {
                        if (f instanceof MainPreferenceFragment prefFrag) {
                            attachLauncherClockPreferences(prefFrag);
                        }
                    }
                }, false);

        getSupportFragmentManager()
                .beginTransaction()
                .replace(R.id.settings_frame, new MainPreferenceFragment())
                .commit();
    }

    private void attachLauncherClockPreferences(PreferenceFragmentCompat prefFrag) {
        androidx.preference.PreferenceScreen screen = prefFrag.getPreferenceScreen();
        if (screen == null || screen.findPreference("launcher_clock_category") != null) return;

        android.content.Context ctx = screen.getContext();
        androidx.preference.PreferenceCategory cat = new androidx.preference.PreferenceCategory(ctx);
        cat.setKey("launcher_clock_category");
        cat.setTitle("Launcher Clock");
        screen.addPreference(cat);

        androidx.preference.SeekBarPreference sizePref = new androidx.preference.SeekBarPreference(ctx);
        sizePref.setKey("launcher_clock_size");
        sizePref.setTitle("Clock Size (%)");
        sizePref.setMin(50);
        sizePref.setMax(220);
        sizePref.setSeekBarIncrement(5);
        sizePref.setDefaultValue(120);
        sizePref.setShowSeekBarValue(true);
        sizePref.setUpdatesContinuously(true);
        cat.addPreference(sizePref);

        androidx.preference.SeekBarPreference posXPref = new androidx.preference.SeekBarPreference(ctx);
        posXPref.setKey("launcher_clock_pos_x");
        posXPref.setTitle("Clock Position X (%)");
        posXPref.setSummary("Negative = left, Positive = right");
        posXPref.setMin(-40);
        posXPref.setMax(40);
        posXPref.setSeekBarIncrement(1);
        posXPref.setDefaultValue(0);
        posXPref.setShowSeekBarValue(true);
        posXPref.setUpdatesContinuously(true);
        cat.addPreference(posXPref);

        androidx.preference.SeekBarPreference posYPref = new androidx.preference.SeekBarPreference(ctx);
        posYPref.setKey("launcher_clock_pos_y");
        posYPref.setTitle("Clock Position Y (%)");
        posYPref.setSummary("Negative = down, Positive = up");
        posYPref.setMin(-40);
        posYPref.setMax(40);
        posYPref.setSeekBarIncrement(1);
        posYPref.setDefaultValue(0);
        posYPref.setShowSeekBarValue(true);
        posYPref.setUpdatesContinuously(true);
        cat.addPreference(posYPref);
    }

    @Override
    public boolean onSupportNavigateUp() {
        getOnBackPressedDispatcher().onBackPressed();
        return true;
    }

    @Override
    public boolean onPreferenceStartFragment(@NonNull PreferenceFragmentCompat caller, @NonNull Preference pref) {
        if (pref.getFragment() == null) throw new AssertionError("no fragment set");

        Fragment fragment;
        try {
            fragment = Class.forName(pref.getFragment())
                    .asSubclass(Fragment.class)
                    .getConstructor()
                    .newInstance();
        } catch (ReflectiveOperationException e) {
            Log.wtf(TAG, "failed to construct fragment", e);
            throw new AssertionError(e);
        }

        getSupportFragmentManager()
                .beginTransaction()
                .setTransition(FragmentTransaction.TRANSIT_FRAGMENT_OPEN)
                .addToBackStack(null)
                .replace(R.id.settings_frame, fragment)
                .commit();
        return true;
    }
}

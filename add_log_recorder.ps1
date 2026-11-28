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
# 1. Create DebugLogRecorder.java (saves full app logcat to Downloads/*.txt)
# ==============================================================================

Write-Utf8File "app/src/main/java/io/benwiegand/projection/geargrinder/util/DebugLogRecorder.java" @'
package io.benwiegand.projection.geargrinder.util;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;
import android.util.Log;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

public class DebugLogRecorder {
    private static final String TAG = "DebugLogRecorder";

    private static final Object LOCK = new Object();
    private static volatile boolean recording = false;
    private static Process logcatProcess = null;
    private static Thread readerThread = null;
    private static File tempLogFile = null;
    private static String currentFileName = null;

    public static boolean isRecording() {
        return recording;
    }

    public static String start(Context context) {
        synchronized (LOCK) {
            if (recording) return currentFileName;

            String stamp = new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(new Date());
            currentFileName = "flywheel_log_" + stamp + ".txt";
            File cacheDir = new File(context.getCacheDir(), "debug_logs");
            if (!cacheDir.exists()) cacheDir.mkdirs();
            tempLogFile = new File(cacheDir, currentFileName);

            recording = true;
            final int pid = android.os.Process.myPid();
            final File target = tempLogFile;

            readerThread = new Thread(() -> {
                try (OutputStreamWriter writer = new OutputStreamWriter(
                        new FileOutputStream(target, false), StandardCharsets.UTF_8)) {
                    writer.write("=== Flywheel Debug Log ===\n");
                    writer.write("Started: " + new Date() + "\n");
                    writer.write("Device: " + Build.MANUFACTURER + " " + Build.MODEL
                            + " (Android " + Build.VERSION.RELEASE + ", API " + Build.VERSION.SDK_INT + ")\n");
                    writer.write("PID: " + pid + "\n");
                    writer.write("==========================\n\n");
                    writer.flush();

                    Process p = new ProcessBuilder(
                            "logcat", "-v", "threadtime", "--pid=" + pid
                    ).redirectErrorStream(true).start();

                    synchronized (LOCK) {
                        logcatProcess = p;
                    }

                    try (BufferedReader reader = new BufferedReader(
                            new InputStreamReader(p.getInputStream(), StandardCharsets.UTF_8))) {
                        String line;
                        while (recording && (line = reader.readLine()) != null) {
                            writer.write(line);
                            writer.write('\n');
                            writer.flush();
                        }
                    }
                } catch (Throwable t) {
                    if (recording) {
                        Log.e(TAG, "Error while recording logs", t);
                    }
                }
            }, "FlywheelLogRecorder");
            readerThread.start();
            Log.i(TAG, "Log recording started: " + currentFileName);
            return currentFileName;
        }
    }

    public static String stopAndSave(Context context) {
        File sourceFile;
        String fileName;

        synchronized (LOCK) {
            if (!recording) return null;
            recording = false;
            if (logcatProcess != null) {
                logcatProcess.destroy();
                logcatProcess = null;
            }
            sourceFile = tempLogFile;
            fileName = currentFileName;
        }

        if (readerThread != null) {
            try {
                readerThread.join(1500);
            } catch (InterruptedException ignored) {}
            readerThread = null;
        }

        if (sourceFile == null || !sourceFile.exists()) return null;

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ContentResolver resolver = context.getContentResolver();
                ContentValues values = new ContentValues();
                values.put(MediaStore.Downloads.DISPLAY_NAME, fileName);
                values.put(MediaStore.Downloads.MIME_TYPE, "text/plain");
                values.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);

                Uri uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values);
                if (uri != null) {
                    try (FileInputStream in = new FileInputStream(sourceFile);
                         OutputStream out = resolver.openOutputStream(uri)) {
                        if (out != null) {
                            byte[] buf = new byte[8192];
                            int len;
                            while ((len = in.read(buf)) > 0) {
                                out.write(buf, 0, len);
                            }
                            out.flush();
                        }
                    }
                    return "Downloads/" + fileName;
                }
            }

            // Fallback for older APIs or if MediaStore insert returns null
            File fallbackDir = context.getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS);
            if (fallbackDir != null) {
                if (!fallbackDir.exists()) fallbackDir.mkdirs();
                File outFile = new File(fallbackDir, fileName);
                try (FileInputStream in = new FileInputStream(sourceFile);
                     FileOutputStream out = new FileOutputStream(outFile)) {
                    byte[] buf = new byte[8192];
                    int len;
                    while ((len = in.read(buf)) > 0) {
                        out.write(buf, 0, len);
                    }
                }
                return outFile.getAbsolutePath();
            }
        } catch (Throwable t) {
            Log.e(TAG, "Failed to export debug log", t);
        }

        return sourceFile.getAbsolutePath();
    }
}
'@

# ==============================================================================
# 2. Wire "Start Logging" / "Stop Logging" into MainActivity.java 3-dot menu
# ==============================================================================

$mainPath = "app/src/main/java/io/benwiegand/projection/geargrinder/MainActivity.java"
$mainText = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $mainPath))

if ($mainText -notmatch 'MENU_TOGGLE_LOGGING_ID') {
    if ($mainText -notmatch 'import android\.widget\.Toast;') {
        $mainText = $mainText -replace '(package [^;]+;)', "`$1`nimport android.widget.Toast;"
    }
    if ($mainText -notmatch 'import io\.benwiegand\.projection\.geargrinder\.util\.DebugLogRecorder;') {
        $mainText = $mainText -replace '(package [^;]+;)', "`$1`nimport io.benwiegand.projection.geargrinder.util.DebugLogRecorder;"
    }

    $toggleMethod = @'
    private static final int MENU_TOGGLE_LOGGING_ID = 9002;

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
'@

    $mainText = $mainText -replace '(public class MainActivity extends [^{]+\{)', "`$1`n$toggleMethod"

    # Add menu item in onCreateOptionsMenu
    if ($mainText -match 'onCreateOptionsMenu\s*\(\s*Menu\s+(\w+)\s*\)\s*\{') {
        $menuVar = $Matches[1]
        $mainText = $mainText -replace '(onCreateOptionsMenu\s*\(\s*Menu\s+\w+\s*\)\s*\{)', "`$1`n        $menuVar.add(Menu.NONE, MENU_TOGGLE_LOGGING_ID, Menu.NONE, DebugLogRecorder.isRecording() ? ""Stop Logging"" : ""Start Logging"").setShowAsAction(MenuItem.SHOW_AS_ACTION_NEVER);"
    }

    # Handle click in onOptionsItemSelected
    if ($mainText -match 'onOptionsItemSelected\s*\([^)]*MenuItem\s+(\w+)\s*\)\s*\{') {
        $itemVar = $Matches[1]
        $mainText = $mainText -replace '(onOptionsItemSelected\s*\([^)]*MenuItem\s+\w+\s*\)\s*\{)', "`$1`n        if ($itemVar.getItemId() == MENU_TOGGLE_LOGGING_ID) { toggleDebugLogging(); return true; }"
    }

    Write-Utf8File $mainPath $mainText
} else {
    Write-Host "Start/Stop Logging menu option already present in MainActivity.java"
}

Write-Host ""
Write-Host "Done! 'Start Logging' / 'Stop Logging' added to the 3-dot menu. Logs save to Downloads/flywheel_log_*.txt."

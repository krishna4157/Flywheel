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
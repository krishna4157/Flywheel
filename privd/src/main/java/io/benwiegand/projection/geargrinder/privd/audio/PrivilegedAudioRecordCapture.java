// package io.benwiegand.projection.geargrinder.privd.audio;

// import android.annotation.SuppressLint;
// import android.content.Context;
// import android.media.AudioAttributes;
// import android.media.AudioFormat;
// import android.media.AudioRecord;
// import android.os.Build;
// import android.util.Log;

// import io.benwiegand.projection.geargrinder.privd.reflected.ReflectedAudioAttributesBuilder;
// import io.benwiegand.projection.geargrinder.privd.reflected.ReflectedAudioRecordBuilder;
// import io.benwiegand.projection.libprivd.audio.AudioRecordCapture;

// public class PrivilegedAudioRecordCapture extends AudioRecordCapture {
//     private static final String TAG = PrivilegedAudioRecordCapture.class.getSimpleName();

//     @SuppressLint("MissingPermission")
//     private static AudioRecord createAudioRecord(Context context, AudioFormat audioFormat, int bufferSize, int audioSource) {

//         AudioRecord.Builder audioRecordBuilder = new AudioRecord.Builder()
//                 .setAudioFormat(audioFormat)
//                 .setBufferSizeInBytes(bufferSize)
//                 .setAudioSource(audioSource);

//         if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
//             audioRecordBuilder.setContext(context);

//         try {
//             AudioAttributes.Builder audioAttributesBuilder = new AudioAttributes.Builder();

//             new ReflectedAudioAttributesBuilder(audioAttributesBuilder)
//                     .setInternalCapturePreset(audioSource)
//                     .addTag(ReflectedAudioRecordBuilder.SUBMIX_FIXED_VOLUME);

//             new ReflectedAudioRecordBuilder(audioRecordBuilder)
//                     .setAudioAttributes(audioAttributesBuilder.build());

//         } catch (Throwable t) {
//             Log.e(TAG, "failed to set custom audio attributes", t);
//         }

//         return audioRecordBuilder.build();
//     }

//     @SuppressLint("MissingPermission")
//     public PrivilegedAudioRecordCapture(Context context, AudioFormat audioFormat, int bufferSize, int audioSource) {
//         super(createAudioRecord(context, audioFormat, bufferSize, audioSource));
//     }

// }
package io.benwiegand.projection.geargrinder.privd.audio;

import android.annotation.SuppressLint;
import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;
import android.util.Log;

import java.lang.reflect.Method;

import io.benwiegand.projection.geargrinder.privd.reflected.ReflectedAudioAttributesBuilder;
import io.benwiegand.projection.geargrinder.privd.reflected.ReflectedAudioRecordBuilder;
import io.benwiegand.projection.libprivd.audio.AudioRecordCapture;

public class PrivilegedAudioRecordCapture extends AudioRecordCapture {
    private static final String TAG = PrivilegedAudioRecordCapture.class.getSimpleName();

    private static final int[] POLICY_CAPTURE_USAGES = new int[] {
            AudioAttributes.USAGE_UNKNOWN,
            AudioAttributes.USAGE_MEDIA,
            AudioAttributes.USAGE_VOICE_COMMUNICATION,
            AudioAttributes.USAGE_VOICE_COMMUNICATION_SIGNALLING,
            AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY,
            AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE,
            AudioAttributes.USAGE_ASSISTANCE_SONIFICATION,
            AudioAttributes.USAGE_GAME,
            AudioAttributes.USAGE_ASSISTANT,
    };

    private static final class CaptureHandle {
        final AudioRecord audioRecord;
        final AudioManager audioManager;
        final Object audioPolicy;

        CaptureHandle(AudioRecord audioRecord, AudioManager audioManager, Object audioPolicy) {
            this.audioRecord = audioRecord;
            this.audioManager = audioManager;
            this.audioPolicy = audioPolicy;
        }
    }

    private final AudioManager audioManager;
    private Object audioPolicy;

    @SuppressLint("MissingPermission")
    private static CaptureHandle createDynamicPolicyCapture(Context context, AudioFormat audioFormat) throws Throwable {
        Context policyContext = context;
        try {
            policyContext = context.createPackageContext("com.android.shell", 0);
        } catch (Throwable t) {
            Log.w(TAG, "could not create shell package context, using default context", t);
        }

        Class<?> mixingRuleClass = Class.forName("android.media.audiopolicy.AudioMixingRule");
        Class<?> mixingRuleBuilderClass = Class.forName("android.media.audiopolicy.AudioMixingRule$Builder");
        Class<?> audioMixClass = Class.forName("android.media.audiopolicy.AudioMix");
        Class<?> audioMixBuilderClass = Class.forName("android.media.audiopolicy.AudioMix$Builder");
        Class<?> audioPolicyClass = Class.forName("android.media.audiopolicy.AudioPolicy");
        Class<?> audioPolicyBuilderClass = Class.forName("android.media.audiopolicy.AudioPolicy$Builder");

        int ruleMatchUsage = mixingRuleClass.getField("RULE_MATCH_ATTRIBUTE_USAGE").getInt(null);
        int routeFlagLoopBack = audioMixClass.getField("ROUTE_FLAG_LOOP_BACK").getInt(null);

        Object ruleBuilder = mixingRuleBuilderClass.getConstructor().newInstance();
        try {
            int mixRolePlayers = mixingRuleClass.getField("MIX_ROLE_PLAYERS").getInt(null);
            mixingRuleBuilderClass.getMethod("setTargetMixRole", int.class).invoke(ruleBuilder, mixRolePlayers);
        } catch (Throwable ignored) {
            // Optional on older API levels
        }

        Method addRule = mixingRuleBuilderClass.getMethod("addRule", AudioAttributes.class, int.class);
        for (int usage : POLICY_CAPTURE_USAGES) {
            AudioAttributes attrs = new AudioAttributes.Builder()
                    .setUsage(usage)
                    .build();
            addRule.invoke(ruleBuilder, attrs, ruleMatchUsage);
        }

        try {
            mixingRuleBuilderClass.getMethod("voiceCommunicationCaptureAllowed", boolean.class)
                    .invoke(ruleBuilder, true);
        } catch (Throwable t) {
            Log.w(TAG, "voiceCommunicationCaptureAllowed not available", t);
        }

        Object mixingRule = mixingRuleBuilderClass.getMethod("build").invoke(ruleBuilder);

        Object mixBuilder = audioMixBuilderClass.getConstructor(mixingRuleClass).newInstance(mixingRule);
        audioMixBuilderClass.getMethod("setFormat", AudioFormat.class).invoke(mixBuilder, audioFormat);
        audioMixBuilderClass.getMethod("setRouteFlags", int.class).invoke(mixBuilder, routeFlagLoopBack);
        Object audioMix = audioMixBuilderClass.getMethod("build").invoke(mixBuilder);

        Object policyBuilder = audioPolicyBuilderClass.getConstructor(Context.class).newInstance(policyContext);
        audioPolicyBuilderClass.getMethod("addMix", audioMixClass).invoke(policyBuilder, audioMix);
        Object audioPolicy = audioPolicyBuilderClass.getMethod("build").invoke(policyBuilder);

        AudioManager audioManager = policyContext.getSystemService(AudioManager.class);
        if (audioManager == null) {
            throw new IllegalStateException("AudioManager is null");
        }

        Method registerPolicy = AudioManager.class.getMethod("registerAudioPolicy", audioPolicyClass);
        int status = (int) registerPolicy.invoke(audioManager, audioPolicy);
        if (status != 0) {
            throw new IllegalStateException("registerAudioPolicy failed with status=" + status);
        }

        try {
            Method createSink = audioPolicyClass.getMethod("createAudioRecordSink", audioMixClass);
            AudioRecord record = (AudioRecord) createSink.invoke(audioPolicy, audioMix);
            if (record == null || record.getState() != AudioRecord.STATE_INITIALIZED) {
                throw new IllegalStateException("createAudioRecordSink returned uninitialized AudioRecord");
            }
            Log.i(TAG, "using dynamic AudioPolicy loopback capture (includes USAGE_ASSISTANT & USAGE_VOICE_COMMUNICATION)");
            return new CaptureHandle(record, audioManager, audioPolicy);
        } catch (Throwable t) {
            try {
                AudioManager.class.getMethod("unregisterAudioPolicy", audioPolicyClass).invoke(audioManager, audioPolicy);
            } catch (Throwable ignored) {
            }
            throw t;
        }
    }

    @SuppressLint("MissingPermission")
    private static AudioRecord createLegacyAudioRecord(Context context, AudioFormat audioFormat, int bufferSize, int audioSource) {
        AudioRecord.Builder audioRecordBuilder = new AudioRecord.Builder()
                .setAudioFormat(audioFormat)
                .setBufferSizeInBytes(bufferSize)
                .setAudioSource(audioSource);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
            audioRecordBuilder.setContext(context);

        try {
            AudioAttributes.Builder audioAttributesBuilder = new AudioAttributes.Builder();

            new ReflectedAudioAttributesBuilder(audioAttributesBuilder)
                    .setInternalCapturePreset(audioSource)
                    .addTag(ReflectedAudioRecordBuilder.SUBMIX_FIXED_VOLUME);

            new ReflectedAudioRecordBuilder(audioRecordBuilder)
                    .setAudioAttributes(audioAttributesBuilder.build());

        } catch (Throwable t) {
            Log.e(TAG, "failed to set custom audio attributes", t);
        }

        return audioRecordBuilder.build();
    }

    @SuppressLint("MissingPermission")
    private static CaptureHandle createCaptureHandle(Context context, AudioFormat audioFormat, int bufferSize, int audioSource) {
        if (audioSource == MediaRecorder.AudioSource.REMOTE_SUBMIX && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                return createDynamicPolicyCapture(context, audioFormat);
            } catch (Throwable t) {
                Log.w(TAG, "dynamic AudioPolicy capture failed, falling back to legacy REMOTE_SUBMIX", t);
            }
        }
        return new CaptureHandle(createLegacyAudioRecord(context, audioFormat, bufferSize, audioSource), null, null);
    }

    private PrivilegedAudioRecordCapture(CaptureHandle handle) {
        super(handle.audioRecord);
        this.audioManager = handle.audioManager;
        this.audioPolicy = handle.audioPolicy;
    }

    @SuppressLint("MissingPermission")
    public PrivilegedAudioRecordCapture(Context context, AudioFormat audioFormat, int bufferSize, int audioSource) {
        this(createCaptureHandle(context, audioFormat, bufferSize, audioSource));
    }

    @Override
    public void destroy() {
        super.destroy();
        if (audioManager != null && audioPolicy != null) {
            Object policy = audioPolicy;
            audioPolicy = null;
            try {
                Class<?> audioPolicyClass = Class.forName("android.media.audiopolicy.AudioPolicy");
                AudioManager.class.getMethod("unregisterAudioPolicy", audioPolicyClass).invoke(audioManager, policy);
                Log.i(TAG, "unregistered dynamic AudioPolicy");
            } catch (Throwable t) {
                Log.e(TAG, "failed to unregister dynamic AudioPolicy", t);
            }
        }
    }
}
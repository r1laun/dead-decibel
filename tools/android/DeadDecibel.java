package com.r1laun.device;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.media.AudioDeviceInfo;
import android.media.AudioManager;
import android.media.audiofx.NoiseSuppressor;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.media.audiofx.AcousticEchoCanceler;
import android.net.wifi.WifiManager;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.util.Enumeration;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/** Foreground voice capture (blocking reader thread), Wi-Fi multicast lock, and LAN IP lookup. */
public final class DeadDecibel extends GodotPlugin {
    private static final String TAG = "DeadDecibelPlugin";
    private volatile AudioRecord mic;
    private AcousticEchoCanceler echoCanceler;
    private NoiseSuppressor suppressor;

    @UsedByGodot public boolean hasHeadphones() {
        Activity a = getActivity();
        if (a == null) return false;
        AudioManager audio = (AudioManager)a.getSystemService(Context.AUDIO_SERVICE);
        if (audio == null) return false;
        for (AudioDeviceInfo dev : audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) {
            switch (dev.getType()) {
                case AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
                case AudioDeviceInfo.TYPE_WIRED_HEADSET:
                case AudioDeviceInfo.TYPE_USB_HEADSET:
                case AudioDeviceInfo.TYPE_BLUETOOTH_A2DP:
                case AudioDeviceInfo.TYPE_BLE_HEADSET:
                    return true;
            }
        }
        return false;
    }
    private Thread readerThread;
    private boolean paused;
    private int activeSampleRate = 16000;
    private final Object bufLock = new Object();
    private final ByteArrayOutputStream pcmQueue = new ByteArrayOutputStream(8192);
    private WifiManager.MulticastLock discovery;

    public DeadDecibel(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "DeadDecibel"; }

    @UsedByGodot public synchronized boolean hasMicPermission() {
        Activity act = getActivity();
        return act != null && act.checkSelfPermission(
                Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
    }

    @UsedByGodot public synchronized int getVoiceSampleRate() {
        return activeSampleRate;
    }

    @UsedByGodot public synchronized boolean isVoiceActive() {
        return mic != null && readerThread != null && readerThread.isAlive();
    }

    @UsedByGodot public synchronized boolean startVoice() {
        if (paused) return false;
        if (!hasMicPermission()) {
            Log.w(TAG, "startVoice: RECORD_AUDIO not granted");
            return false;
        }
        if (isVoiceActive()) return true;
        stopVoice();

        // Request platform voice preprocessing without changing global output routing.
        int[] sources = new int[] {
            MediaRecorder.AudioSource.VOICE_COMMUNICATION,
            MediaRecorder.AudioSource.MIC,
            MediaRecorder.AudioSource.DEFAULT
        };
        int[] rates = new int[] { 16000, 44100, 48000 };

        for (int rate : rates) {
            int min = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT);
            if (min <= 0) continue;
            int bufSize = Math.max(min * 4, (rate / 5) * 2); // >= 200ms ring in HAL
            for (int src : sources) {
                AudioRecord rec = null;
                try {
                    rec = new AudioRecord(src, rate, AudioFormat.CHANNEL_IN_MONO,
                            AudioFormat.ENCODING_PCM_16BIT, bufSize);
                    if (rec.getState() == AudioRecord.STATE_INITIALIZED) {
                        enableEchoCancellation(rec);
                        rec.startRecording();
                        if (rec.getRecordingState() == AudioRecord.RECORDSTATE_RECORDING) {
                            mic = rec;
                            activeSampleRate = rate;
                            synchronized (bufLock) {
                                pcmQueue.reset();
                            }
                            final AudioRecord activeRec = rec;
                            readerThread = new Thread(() -> readLoop(activeRec, rate), "DeadDecibelMic");
                            readerThread.setDaemon(true);
                            readerThread.start();
                            Log.i(TAG, "startVoice OK: src=" + src + " rate=" + rate + " buf=" + bufSize);
                            return true;
                        }
                    }
                } catch (RuntimeException e) {
                    Log.w(TAG, "startVoice candidate failed src=" + src + " rate=" + rate, e);
                }
                releaseEchoCancellation();
                if (rec != null) {
                    try { rec.release(); } catch (RuntimeException ignored) { }
                }
            }
        }
        stopVoice();
        Log.e(TAG, "startVoice: all AudioRecord configurations failed");
        return false;
    }

    private void readLoop(AudioRecord rec, int rate) {
        byte[] block = new byte[rate / 50 * 2]; // 20 ms of mono PCM16
        try {
            while (mic == rec) {
                int n = rec.read(block, 0, block.length, AudioRecord.READ_BLOCKING);
                if (n <= 0) {
                    if (mic == rec) Log.w(TAG, "AudioRecord.read stopped: " + n);
                    return; // isVoiceActive() will report a dead reader, even after ERROR_DEAD_OBJECT.
                }
                synchronized (bufLock) {
                    if (mic != rec) return;
                    if (pcmQueue.size() + n > block.length * 15) pcmQueue.reset();
                    pcmQueue.write(block, 0, n);
                }
            }
        } catch (RuntimeException e) {
            if (mic == rec) Log.w(TAG, "AudioRecord reader interrupted", e);
        }
    }

    private void enableEchoCancellation(AudioRecord rec) {
        try {
            if (AcousticEchoCanceler.isAvailable()) {
                echoCanceler = AcousticEchoCanceler.create(rec.getAudioSessionId());
                if (echoCanceler != null) echoCanceler.setEnabled(true);
            }
        } catch (RuntimeException ignored) {
            releaseEchoCancellation();
        }
        try {
            if (NoiseSuppressor.isAvailable()) {
                suppressor = NoiseSuppressor.create(rec.getAudioSessionId());
                if (suppressor != null) suppressor.setEnabled(true);
            }
        } catch (RuntimeException ignored) { }
    }

    private void releaseEchoCancellation() {
        if (suppressor != null) {
            try { suppressor.release(); } catch (RuntimeException ignored) { }
            suppressor = null;
        }
        if (echoCanceler == null) return;
        try { echoCanceler.release(); } catch (RuntimeException ignored) { }
        echoCanceler = null;
    }

    @UsedByGodot public byte[] readVoice() {
        synchronized (bufLock) {
            if (pcmQueue.size() == 0) return new byte[0];
            byte[] out = pcmQueue.toByteArray();
            pcmQueue.reset();
            return out;
        }
    }

    @UsedByGodot public synchronized void stopVoice() {
        AudioRecord rec = mic;
        mic = null;
        if (rec != null) {
            try {
                if (rec.getRecordingState() == AudioRecord.RECORDSTATE_RECORDING) {
                    rec.stop();
                }
            } catch (RuntimeException ignored) { }
        }
        if (readerThread != null) {
            try {
                readerThread.join(120);
            } catch (InterruptedException ignored) { Thread.currentThread().interrupt(); }
            readerThread = null;
        }
        releaseEchoCancellation();
        if (rec != null) {
            try { rec.release(); } catch (RuntimeException ignored) { }
        }
        synchronized (bufLock) {
            pcmQueue.reset();
        }
    }

    @UsedByGodot public synchronized void listenForRooms(boolean active) {
        if (!active) {
            if (discovery != null) {
                try {
                    if (discovery.isHeld()) discovery.release();
                } catch (RuntimeException ignored) { }
            }
            discovery = null;
        } else if (discovery == null && getActivity() != null) {
            try {
                WifiManager wifi = (WifiManager)getActivity().getApplicationContext()
                        .getSystemService(Context.WIFI_SERVICE);
                if (wifi != null) {
                    discovery = wifi.createMulticastLock("DeadDecibelRooms");
                    discovery.setReferenceCounted(false);
                    discovery.acquire();
                }
            } catch (RuntimeException ignored) {
                discovery = null;
            }
        }
    }

    @UsedByGodot public String getLanIp() {
        String fallback = "";
        try {
            Enumeration<NetworkInterface> ifaces = NetworkInterface.getNetworkInterfaces();
            while (ifaces != null && ifaces.hasMoreElements()) {
                NetworkInterface iface = ifaces.nextElement();
                if (!iface.isUp() || iface.isLoopback()) continue;
                String name = iface.getName() == null ? "" : iface.getName().toLowerCase();
                boolean isWifi = name.startsWith("wlan") || name.startsWith("ap") || name.startsWith("swlan") || name.startsWith("eth");
                Enumeration<InetAddress> addrs = iface.getInetAddresses();
                while (addrs.hasMoreElements()) {
                    InetAddress addr = addrs.nextElement();
                    if (!(addr instanceof Inet4Address) || addr.isLoopbackAddress()) continue;
                    String ip = addr.getHostAddress();
                    if (ip == null) continue;
                    if (!isPrivateLanIp(ip)) continue;
                    if (isWifi) return ip;
                    if (fallback.isEmpty()) fallback = ip;
                }
            }
        } catch (Throwable ignored) { }
        return fallback;
    }

    private static boolean isPrivateLanIp(String ip) {
        if (ip.startsWith("192.168.") || ip.startsWith("10.")) return true;
        if (ip.startsWith("172.")) {
            String[] parts = ip.split("\\.");
            if (parts.length == 4) {
                try {
                    int b = Integer.parseInt(parts[1]);
                    return b >= 16 && b <= 31;
                } catch (NumberFormatException ignored) { }
            }
        }
        return false;
    }

    @UsedByGodot public boolean shareText(final String chooserTitle, final String text) {
        final Activity act = getActivity();
        if (act == null || text == null || text.isEmpty()) return false;
        try {
            act.runOnUiThread(() -> {
                try {
                    Intent send = new Intent(Intent.ACTION_SEND);
                    send.setType("text/plain");
                    send.putExtra(Intent.EXTRA_TEXT, text);
                    String title = (chooserTitle != null && !chooserTitle.isEmpty()) ? chooserTitle : "Dead Decibel";
                    Intent chooser = Intent.createChooser(send, title);
                    act.startActivity(chooser);
                } catch (Throwable t) {
                    Log.w(TAG, "shareText failed", t);
                }
            });
            return true;
        } catch (Throwable t) {
            Log.w(TAG, "shareText dispatch failed", t);
            return false;
        }
    }

    @UsedByGodot public boolean requestInAppReview() {
        final Activity act = getActivity();
        if (act == null) return false;
        try {
            Class<?> factoryClass = Class.forName("com.google.android.play.core.review.ReviewManagerFactory");
            Method createMethod = factoryClass.getMethod("create", Context.class);
            final Object manager = createMethod.invoke(null, act);
            if (manager == null) return false;
            Method reqMethod = manager.getClass().getMethod("requestReviewFlow");
            Object task = reqMethod.invoke(manager);
            if (task == null) return false;
            Class<?> listenerClass = Class.forName("com.google.android.gms.tasks.OnCompleteListener");
            Object listener = Proxy.newProxyInstance(
                listenerClass.getClassLoader(),
                new Class<?>[] { listenerClass },
                (proxy, method, args) -> {
                    if ("onComplete".equals(method.getName()) && args != null && args.length == 1 && args[0] != null) {
                        try {
                            Object completedTask = args[0];
                            Boolean ok = (Boolean) completedTask.getClass().getMethod("isSuccessful").invoke(completedTask);
                            if (Boolean.TRUE.equals(ok)) {
                                final Object reviewInfo = completedTask.getClass().getMethod("getResult").invoke(completedTask);
                                if (reviewInfo != null) {
                                    act.runOnUiThread(() -> {
                                        try {
                                            for (Method m : manager.getClass().getMethods()) {
                                                if ("launchReviewFlow".equals(m.getName()) && m.getParameterCount() == 2) {
                                                    m.invoke(manager, act, reviewInfo);
                                                    Log.i(TAG, "In-App Review flow launched");
                                                    break;
                                                }
                                            }
                                        } catch (Throwable t) {
                                            Log.w(TAG, "launchReviewFlow failed", t);
                                        }
                                    });
                                }
                            }
                        } catch (Throwable t) {
                            Log.w(TAG, "requestReviewFlow callback failed", t);
                        }
                    }
                    return null;
                }
            );
            task.getClass().getMethod("addOnCompleteListener", listenerClass).invoke(task, listener);
            return true;
        } catch (Throwable t) {
            Log.w(TAG, "requestInAppReview unavailable", t);
            return false;
        }
    }

    @Override public synchronized void onMainPause() {
        paused = true;
        stopVoice();
        listenForRooms(false);
    }
    @Override public synchronized void onMainResume() { paused = false; }
    @Override public void onMainDestroy() { onMainPause(); }
}

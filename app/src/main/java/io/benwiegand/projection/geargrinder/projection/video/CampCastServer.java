package io.benwiegand.projection.geargrinder.projection.video;

import android.util.Base64;
import android.util.Log;
import android.view.MotionEvent;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.ByteArrayOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.LinkedBlockingQueue;

public class CampCastServer {
    private static final String TAG = "CampCastServer";
    public static final int PORT = 8765;
    private static final String WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

    public interface TouchInjector {
        void injectNormalizedTouch(int action, float normX, float normY);
    }

    public interface StateListener {
        void onStateChanged(boolean isRunning);
    }
    public interface ClientListener {
        void onClientsChanged(int clientCount);
    }
    private static final CopyOnWriteArrayList<StateListener> stateListeners = new CopyOnWriteArrayList<>();
    private static final CopyOnWriteArrayList<ClientListener> clientListeners = new CopyOnWriteArrayList<>();

    public static void addStateListener(StateListener listener) {
        stateListeners.add(listener);
    }

    public static void removeStateListener(StateListener listener) {
        stateListeners.remove(listener);
    }

    public static void addClientListener(ClientListener listener) {
        clientListeners.add(listener);
    }

    public static void removeClientListener(ClientListener listener) {
        clientListeners.remove(listener);
    }

    private static volatile boolean running = false;
    private static ServerSocket serverSocket;
    private static Thread acceptThread;
    private static Thread touchThread;
    private static final LinkedBlockingQueue<float[]> touchQueue = new LinkedBlockingQueue<>(64);

    private static volatile VideoEncoder activeEncoder;
    private static volatile TouchInjector touchInjector;

    private static final Object configLock = new Object();
    private static byte[] cachedConfigPacket;
    private static int cachedWidth = 1920;
    private static int cachedHeight = 1080;

    private static final CopyOnWriteArrayList<WsClient> clients = new CopyOnWriteArrayList<>();

    public static boolean isRunning() {
        return running;
    }

    public static boolean hasClients() {
        return running && !clients.isEmpty();
    }

    public static void setActiveEncoder(VideoEncoder encoder) {
        activeEncoder = encoder;
    }

    public static void clearActiveEncoder(VideoEncoder encoder) {
        if (activeEncoder == encoder) activeEncoder = null;
    }

    public static void setTouchInjector(TouchInjector injector) {
        touchInjector = injector;
    }

    public static void clearTouchInjector() {
        touchInjector = null;
    }

    public static synchronized void start() throws IOException {
        if (running) return;
        serverSocket = new ServerSocket(PORT);
        running = true;
        touchQueue.clear();
        touchThread = new Thread(CampCastServer::touchLoop, "CampCastTouch");
        touchThread.setDaemon(true);
        touchThread.setPriority(Thread.MAX_PRIORITY);
        touchThread.start();
        acceptThread = new Thread(CampCastServer::acceptLoop, "CampCastAccept");
        acceptThread.setDaemon(true);
        acceptThread.start();
        Log.i(TAG, "CampCastServer started on port " + PORT);
        for (StateListener l : stateListeners) l.onStateChanged(true);
    }

    public static synchronized void stop() {
        if (!running) return;
        running = false;
        if (serverSocket != null) {
            try { serverSocket.close(); } catch (IOException ignored) {}
            serverSocket = null;
        }
        if (touchThread != null) {
            touchThread.interrupt();
            touchThread = null;
        }
        for (WsClient c : clients) c.close();
        clients.clear();
        Log.i(TAG, "CampCastServer stopped");
        for (StateListener l : stateListeners) l.onStateChanged(false);
    }

    private static void touchLoop() {
        while (running) {
            try {
                float[] ev = touchQueue.take();
                // conflate moves
                if (ev[0] == MotionEvent.ACTION_MOVE) {
                    float[] next;
                    while ((next = touchQueue.peek()) != null && next[0] == MotionEvent.ACTION_MOVE) {
                        ev = touchQueue.poll();
                    }
                }
                TouchInjector inj = touchInjector;
                if (inj != null) {
                    inj.injectNormalizedTouch((int) ev[0], ev[1], ev[2]);
                }
            } catch (InterruptedException e) {
                break;
            }
        }
    }

    public static List<String> getCandidateUrls() {
        List<String> urls = new ArrayList<>();
        try {
            for (NetworkInterface nif : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!nif.isUp() || nif.isLoopback()) continue;
                for (InetAddress addr : Collections.list(nif.getInetAddresses())) {
                    if (addr instanceof Inet4Address && !addr.isLoopbackAddress()) {
                        urls.add("http://" + addr.getHostAddress() + ":" + PORT + "  (" + nif.getName() + ")");
                    }
                }
            }
        } catch (Throwable t) {
            Log.w(TAG, "Failed to enumerate IPs", t);
        }
        return urls;
    }

    public static void onCodecConfig(byte[] data, int width, int height) {
        byte[] packet = buildFramePacket((byte) 0, width, height, 0L, data);
        synchronized (configLock) {
            cachedConfigPacket = packet;
            cachedWidth = width;
            cachedHeight = height;
        }
        if (hasClients()) broadcast(packet, true);
    }

    public static void onEncodedFrame(byte[] data, int width, int height, boolean isKeyFrame, long ptsUs) {
        if (!hasClients()) return;
        byte[] packet = buildFramePacket(isKeyFrame ? (byte) 1 : (byte) 2, width, height, ptsUs, data);
        broadcast(packet, isKeyFrame);
    }

    private static byte[] buildFramePacket(byte flags, int width, int height, long ptsUs, byte[] payload) {
        ByteBuffer bb = ByteBuffer.allocate(13 + payload.length);
        bb.put(flags);
        bb.putShort((short) width);
        bb.putShort((short) height);
        bb.putLong(ptsUs);
        bb.put(payload);
        return bb.array();
    }

    private static void broadcast(byte[] packet, boolean important) {
        for (WsClient c : clients) {
            c.enqueue(packet, important);
        }
    }

    private static void acceptLoop() {
        while (running && serverSocket != null) {
            try {
                Socket sock = serverSocket.accept();
                sock.setTcpNoDelay(true);
                Thread t = new Thread(() -> handleConnection(sock), "CampCastClient");
                t.setDaemon(true);
                t.start();
            } catch (IOException e) {
                if (running) Log.w(TAG, "Accept error", e);
            }
        }
    }

    private static void handleConnection(Socket sock) {
        try {
            BufferedInputStream in = new BufferedInputStream(sock.getInputStream());
            BufferedOutputStream out = new BufferedOutputStream(sock.getOutputStream());

            String requestLine = readLine(in);
            if (requestLine == null) {
                sock.close();
                return;
            }
            String[] parts = requestLine.split(" ");
            String path = parts.length >= 2 ? parts[1] : "/";

            String wsKey = null;
            String line;
            while ((line = readLine(in)) != null && !line.isEmpty()) {
                int colon = line.indexOf(':');
                if (colon > 0) {
                    String k = line.substring(0, colon).trim().toLowerCase();
                    String v = line.substring(colon + 1).trim();
                    if ("sec-websocket-key".equals(k)) wsKey = v;
                }
            }

            if (path.startsWith("/ws") && wsKey != null) {
                String accept = computeWsAccept(wsKey);
                String resp = "HTTP/1.1 101 Switching Protocols\r\n"
                        + "Upgrade: websocket\r\n"
                        + "Connection: Upgrade\r\n"
                        + "Sec-WebSocket-Accept: " + accept + "\r\n\r\n";
                out.write(resp.getBytes(StandardCharsets.US_ASCII));
                out.flush();

                WsClient client = new WsClient(sock, in, out);
                clients.add(client);
                Log.i(TAG, "Browser client connected (" + clients.size() + " active)");
                for (ClientListener l : clientListeners) l.onClientsChanged(clients.size());

                byte[] cfg;
                synchronized (configLock) {
                    cfg = cachedConfigPacket;
                }
                if (cfg != null) client.enqueue(cfg, true);

                VideoEncoder enc = activeEncoder;
                if (enc != null) enc.requestSyncFrame();

                client.runLoop();
                clients.remove(client);
                client.close();
                Log.i(TAG, "Browser client disconnected (" + clients.size() + " active)");
                for (ClientListener l : clientListeners) l.onClientsChanged(clients.size());
            } else {
                byte[] html = HTML_PAGE.getBytes(StandardCharsets.UTF_8);
                String resp = "HTTP/1.1 200 OK\r\n"
                        + "Content-Type: text/html; charset=utf-8\r\n"
                        + "Content-Length: " + html.length + "\r\n"
                        + "Cache-Control: no-store\r\n"
                        + "Connection: close\r\n\r\n";
                out.write(resp.getBytes(StandardCharsets.US_ASCII));
                out.write(html);
                out.flush();
                sock.close();
            }
        } catch (Throwable t) {
            try { sock.close(); } catch (IOException ignored) {}
        }
    }

    private static String readLine(InputStream in) throws IOException {
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        int prev = -1, curr;
        while ((curr = in.read()) != -1) {
            if (curr == '\n') {
                byte[] b = baos.toByteArray();
                int len = (prev == '\r' && b.length > 0) ? b.length - 1 : b.length;
                return new String(b, 0, len, StandardCharsets.US_ASCII);
            }
            baos.write(curr);
            prev = curr;
        }
        return baos.size() == 0 ? null : baos.toString(StandardCharsets.US_ASCII.name());
    }

    private static String computeWsAccept(String key) throws Exception {
        MessageDigest sha1 = MessageDigest.getInstance("SHA-1");
        byte[] hash = sha1.digest((key + WS_GUID).getBytes(StandardCharsets.US_ASCII));
        return Base64.encodeToString(hash, Base64.NO_WRAP);
    }

    private static class WsClient {
        private final Socket sock;
        private final InputStream in;
        private final OutputStream out;
        private final LinkedBlockingQueue<byte[]> queue = new LinkedBlockingQueue<>(12);
        private volatile boolean open = true;
        private final Thread writerThread;

        WsClient(Socket sock, InputStream in, OutputStream out) {
            this.sock = sock;
            this.in = in;
            this.out = out;
            this.writerThread = new Thread(this::writeLoop, "CampCastWriter");
            this.writerThread.setDaemon(true);
            this.writerThread.start();
        }

        void enqueue(byte[] payload, boolean important) {
            if (!open) return;
            if (!queue.offer(payload)) {
                if (important) {
                    queue.poll();
                    queue.offer(payload);
                }
            }
        }

        private void writeLoop() {
            try {
                while (open) {
                    byte[] payload = queue.take();
                    writeWsFrame(0x02, payload);
                }
            } catch (Throwable t) {
                close();
            }
        }

        private synchronized void writeWsFrame(int opcode, byte[] payload) throws IOException {
            out.write(0x80 | (opcode & 0x0F));
            int len = payload.length;
            if (len < 126) {
                out.write(len);
            } else if (len < 65536) {
                out.write(126);
                out.write((len >> 8) & 0xFF);
                out.write(len & 0xFF);
            } else {
                out.write(127);
                for (int i = 7; i >= 0; i--) {
                    out.write((int) (((long) len >> (i * 8)) & 0xFF));
                }
            }
            out.write(payload);
            out.flush();
        }

        void runLoop() {
            try {
                while (open) {
                    int b0 = in.read();
                    int b1 = in.read();
                    if (b0 == -1 || b1 == -1) break;
                    int opcode = b0 & 0x0F;
                    boolean masked = (b1 & 0x80) != 0;
                    long len = b1 & 0x7F;
                    if (len == 126) {
                        len = ((in.read() & 0xFF) << 8) | (in.read() & 0xFF);
                    } else if (len == 127) {
                        len = 0;
                        for (int i = 0; i < 8; i++) len = (len << 8) | (in.read() & 0xFF);
                    }
                    byte[] mask = new byte[4];
                    if (masked) readFully(in, mask);
                    if (len > 65536) break;
                    byte[] data = new byte[(int) len];
                    readFully(in, data);
                    if (masked) {
                        for (int i = 0; i < data.length; i++) data[i] ^= mask[i & 3];
                    }
                    if (opcode == 0x08) break;
                    if (opcode == 0x09) {
                        writeWsFrame(0x0A, data);
                    } else if (opcode == 0x01) {
                        handleTextMessage(new String(data, StandardCharsets.UTF_8));
                    }
                }
            } catch (Throwable ignored) {
            }
        }

        private void handleTextMessage(String msg) {
            if (msg != null && msg.startsWith("LOG:")) { android.util.Log.i("CampCastBrowser", msg.substring(4)); } else if ("K".equals(msg)) {
                VideoEncoder enc = activeEncoder;
                if (enc != null) enc.requestSyncFrame();
                return;
            }
            if (touchInjector == null) return;
            String[] p = msg.split(",");
            if (p.length != 3) return;
            try {
                float nx = Float.parseFloat(p[1]);
                float ny = Float.parseFloat(p[2]);
                int action;
                switch (p[0]) {
                    case "D" -> action = MotionEvent.ACTION_DOWN;
                    case "M" -> action = MotionEvent.ACTION_MOVE;
                    case "U" -> action = MotionEvent.ACTION_UP;
                    default -> action = MotionEvent.ACTION_CANCEL;
                }
                float[] ev = new float[] { action, nx, ny };
                if (!touchQueue.offer(ev)) {
                    touchQueue.poll();
                    touchQueue.offer(ev);
                }
            } catch (NumberFormatException ignored) {}
        }

        void close() {
            open = false;
            writerThread.interrupt();
            try { sock.close(); } catch (IOException ignored) {}
        }

        private static void readFully(InputStream in, byte[] buf) throws IOException {
            int off = 0;
            while (off < buf.length) {
                int n = in.read(buf, off, buf.length - off);
                if (n < 0) throw new EOFException();
                off += n;
            }
        }
    }

    private static final String HTML_PAGE = """
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>VF7 Camp Cast</title>
<style>
  html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden;touch-action:none;user-select:none;font-family:sans-serif;}
  #stage{position:fixed;top:0;left:0;right:0;bottom:var(--vf7-bar,15%);background:#000;overflow:hidden;}
  video{position:absolute;inset:0;width:100%;height:100%;object-fit:fill;background:#000;pointer-events:none;transform:translateZ(0);will-change:transform;}
  #controls{position:absolute;bottom:10px;right:12px;z-index:25;display:flex;gap:8px;align-items:center;}
  #fsBtn,#fitBtn{background:rgba(20,24,32,0.82);color:#fff;border:1px solid rgba(255,255,255,0.34);border-radius:999px;padding:10px 16px;font-size:14px;font-weight:600;cursor:pointer;backdrop-filter:blur(8px);touch-action:manipulation;box-shadow:0 4px 14px rgba(0,0,0,0.55);}
  #status{position:absolute;bottom:18px;left:18px;z-index:20;color:rgba(255,255,255,0.75);font-size:13px;background:rgba(0,0,0,0.5);padding:6px 12px;border-radius:8px;pointer-events:none;}
  #stage:fullscreen,#stage:-webkit-full-screen{bottom:0 !important;}
  #stage:fullscreen #controls,#stage:-webkit-full-screen #controls{opacity:0.25;}
  #stage:fullscreen #status,#stage:-webkit-full-screen #status{display:none;}
</style>
</head>
<body>
<div id="stage">
  <video id="v" autoplay muted playsinline></video>
  <div id="controls"><button id="fitBtn">Fit: 15%</button><button id="fsBtn">Full Screen</button></div>
  <div id="status">Connecting to Flywheel...</div>
</div>
<script>
const stage = document.getElementById('stage');
const video = document.getElementById('v');
const fsBtn = document.getElementById('fsBtn');
const statusEl = document.getElementById('status');
const fitBtn = document.getElementById('fitBtn');
const BAR_STEPS = [15, 18, 22, 10, 0];
let barPct = parseInt(localStorage.getItem('vf7_bar_pct') || '15', 10);
if (isNaN(barPct)) barPct = 15;
function applyBarInset() {
  stage.style.setProperty('--vf7-bar', barPct + '%');
  if (fitBtn) fitBtn.textContent = 'Fit: ' + barPct + '%';
}
applyBarInset();
if (fitBtn) {
  fitBtn.addEventListener('click', (e) => {
    e.stopPropagation();
    const idx = BAR_STEPS.indexOf(barPct);
    barPct = BAR_STEPS[(idx + 1) % BAR_STEPS.length];
    localStorage.setItem('vf7_bar_pct', String(barPct));
    applyBarInset();
  });
}

fsBtn.addEventListener('click', (e) => {
  e.stopPropagation();
  if (document.fullscreenElement || document.webkitFullscreenElement) {
    (document.exitFullscreen || document.webkitExitFullscreen).call(document);
  } else {
    if (stage.requestFullscreen) stage.requestFullscreen();
    else if (stage.webkitRequestFullscreen) stage.webkitRequestFullscreen();
    else if (video.webkitEnterFullscreen) video.webkitEnterFullscreen();
  }
});
document.addEventListener('fullscreenchange', () => {
  fsBtn.textContent = document.fullscreenElement ? 'Exit Full Screen' : 'Full Screen';
});

function u32(v){return [(v>>>24)&255,(v>>>16)&255,(v>>>8)&255,v&255];}
function u16(v){return [(v>>>8)&255,v&255];}
function box(type, ...parts) {
  let len = 8;
  for (const p of parts) len += p.length;
  const out = new Uint8Array(len);
  out.set(u32(len), 0);
  for (let i=0;i<4;i++) out[4+i] = type.charCodeAt(i);
  let off = 8;
  for (const p of parts) { out.set(p, off); off += p.length; }
  return out;
}
function splitNals(buf) {
  const nals = [];
  let i = 0, n = buf.length;
  while (i < n) {
    let sc = 0;
    if (i+3 < n && buf[i]===0 && buf[i+1]===0 && buf[i+2]===0 && buf[i+3]===1) sc = 4;
    else if (i+2 < n && buf[i]===0 && buf[i+1]===0 && buf[i+2]===1) sc = 3;
    if (!sc) { i++; continue; }
    const start = i + sc;
    let j = start;
    while (j < n) {
      if (j+3 < n && buf[j]===0 && buf[j+1]===0 && buf[j+2]===0 && buf[j+3]===1) break;
      if (j+2 < n && buf[j]===0 && buf[j+1]===0 && buf[j+2]===1) break;
      j++;
    }
    if (j > start) nals.push(buf.subarray(start, j));
    i = j;
  }
  return nals;
}
function buildInitSegment(sps, pps, w, h) {
  const ftyp = box('ftyp', new Uint8Array([
    0x69,0x73,0x6f,0x6d, 0,0,2,0,
    0x69,0x73,0x6f,0x6d, 0x69,0x73,0x6f,0x32, 0x61,0x76,0x63,0x31, 0x6d,0x70,0x34,0x31
  ]));
  const mvhd = box('mvhd', new Uint8Array([
    0,0,0,0, 0,0,0,0, 0,0,0,0, ...u32(90000), 0,0,0,0,
    0,1,0,0, 1,0, 0,0, 0,0,0,0, 0,0,0,0,
    0,1,0,0,0,0,0,0,0,0,0,0, 0,0,0,0,0,1,0,0,0,0,0,0, 0,0,0,0,0,0,0,0,64,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0, ...u32(2)
  ]));
  const tkhd = box('tkhd', new Uint8Array([
    0,0,0,3, 0,0,0,0, 0,0,0,0, ...u32(1), 0,0,0,0, 0,0,0,0,
    0,0,0,0,0,0,0,0, 0,0,0,0, 0,0,0,0,
    0,1,0,0,0,0,0,0,0,0,0,0, 0,0,0,0,0,1,0,0,0,0,0,0, 0,0,0,0,0,0,0,0,64,0,0,0,
    ...u32(w<<16), ...u32(h<<16)
  ]));
  const mdhd = box('mdhd', new Uint8Array([0,0,0,0, 0,0,0,0, 0,0,0,0, ...u32(90000), 0,0,0,0, 0x55,0xc4, 0,0]));
  const hdlr = box('hdlr', new Uint8Array([0,0,0,0, 0,0,0,0, 0x76,0x69,0x64,0x65, 0,0,0,0,0,0,0,0,0,0,0,0, 0x56,0x69,0x64,0x65,0x6f,0]));
  const vmhd = box('vmhd', new Uint8Array([0,0,0,1, 0,0,0,0,0,0,0,0]));
  const url = box('url ', new Uint8Array([0,0,0,1]));
  const dref = box('dref', new Uint8Array([0,0,0,0, ...u32(1)]), url);
  const dinf = box('dinf', dref);
  const avcC = box('avcC', new Uint8Array([
    1, sps[1], sps[2], sps[3], 0xff, 0xe1, ...u16(sps.length), ...sps, 1, ...u16(pps.length), ...pps
  ]));
  const avc1Head = new Uint8Array(78);
  avc1Head.set([0,1], 6);
  avc1Head.set(u16(w), 24);
  avc1Head.set(u16(h), 26);
  avc1Head.set([0,0x48,0,0, 0,0x48,0,0], 28);
  avc1Head.set([0,1], 40);
  avc1Head.set([0,0x18, 0xff,0xff], 74);
  const avc1 = box('avc1', avc1Head, avcC);
  const stsd = box('stsd', new Uint8Array([0,0,0,0, ...u32(1)]), avc1);
  const empty = new Uint8Array([0,0,0,0, 0,0,0,0]);
  const stbl = box('stbl', stsd, box('stts', empty), box('stsc', empty), box('stsz', new Uint8Array([0,0,0,0,0,0,0,0,0,0,0,0])), box('stco', empty));
  const minf = box('minf', vmhd, dinf, stbl);
  const mdia = box('mdia', mdhd, hdlr, minf);
  const trak = box('trak', tkhd, mdia);
  const trex = box('trex', new Uint8Array([0,0,0,0, ...u32(1), ...u32(1), ...u32(3000), 0,0,0,0, 0,0,0,0]));
  const mvex = box('mvex', trex);
  const moov = box('moov', mvhd, trak, mvex);
  const out = new Uint8Array(ftyp.length + moov.length);
  out.set(ftyp, 0); out.set(moov, ftyp.length);
  return out;
}
function buildFragment(seq, dts, dur, avcc, isKey) {
  const mfhd = box('mfhd', new Uint8Array([0,0,0,0, ...u32(seq)]));
  const tfhd = box('tfhd', new Uint8Array([0,2,0,0, ...u32(1)]));
  const hi = Math.floor(dts / 4294967296), lo = dts >>> 0;
  const tfdt = box('tfdt', new Uint8Array([1,0,0,0, ...u32(hi), ...u32(lo)]));
  const flags = isKey ? 0x02000000 : 0x01010000;
  const trun = box('trun', new Uint8Array([0,0,7,1, ...u32(1), ...u32(108), ...u32(dur), ...u32(avcc.length), ...u32(flags)]));
  const traf = box('traf', tfhd, tfdt, trun);
  const moof = box('moof', mfhd, traf);
  const mdat = box('mdat', avcc);
  const out = new Uint8Array(moof.length + mdat.length);
  out.set(moof, 0); out.set(mdat, moof.length);
  return out;
}

let ms = null, sb = null, msUrl = null, queue = [];
let sps = null, pps = null, inited = false, gotKey = false;
let seq = 1, dts = 0, lastPtsUs = -1, vidW = 1280, vidH = 720, ws = null;
let keyTimes = [];
let lastResetTs = 0, lastFrameRxTs = 0, lastPlayCheckTime = -1, stallChecks = 0, lastSeekTs = 0;
let statRxFrames = 0, statKeys = 0, statLastDecoded = 0, statLastDropped = 0;

function sendLog(msg) {
  try {
    if (ws && ws.readyState === 1) ws.send('LOG:' + msg);
  } catch (_) {}
}

function safeSeekLive(start, end, reason) {
  const now = performance.now();
  if (video.seeking || (now - lastSeekTs) < 1500) return false;
  let target = Math.max(start, end - 0.15);
  // Snap to latest buffered keyframe if recent, to avoid mid-GOP decoder flush stall
  for (let i = keyTimes.length - 1; i >= 0; i--) {
    const kt = keyTimes[i];
    if (kt >= start && kt <= end - 0.05 && (end - kt) <= 1.2) {
      target = kt;
      break;
    }
  }
  const from = video.currentTime;
  lastSeekTs = now;
  video.currentTime = target;
  video.playbackRate = 1.0;
  sendLog(`seek reason=${reason} from=${from.toFixed(2)} to=${target.toFixed(2)} buf=${start.toFixed(2)}..${end.toFixed(2)}`);
  return true;
}

function resetMse(reason) {
  const now = performance.now();
  if (now - lastResetTs < 1500) return;
  lastResetTs = now;
  sendLog(`resetMse reason=${reason || 'unknown'} ct=${video.currentTime.toFixed(2)} q=${queue.length} ready=${video.readyState}`);
  queue = [];
  gotKey = false;
  inited = false;
  seq = 1;
  dts = 0;
  lastPtsUs = -1;
  keyTimes = [];
  stallChecks = 0;
  sb = null;
  ms = null;
  if (msUrl) { try { URL.revokeObjectURL(msUrl); } catch (_) {} msUrl = null; }
  if (sps && pps) initMse(vidW, vidH);
  if (ws && ws.readyState === 1) ws.send('K');
}

video.addEventListener('error', () => {
  const err = video.error ? `${video.error.code}:${video.error.message || ''}` : 'none';
  resetMse('video_error_' + err);
});
video.addEventListener('waiting', () => sendLog(`waiting ct=${video.currentTime.toFixed(2)} ready=${video.readyState}`));
video.addEventListener('stalled', () => sendLog(`stalled ct=${video.currentTime.toFixed(2)} ready=${video.readyState}`));

// 1s stall watchdog (only resets when unplayed buffered frames are genuinely stuck)
setInterval(() => {
  if (!inited || !gotKey) return;
  const now = performance.now();
  if (now - lastFrameRxTs > 6500) {
    if (ws && ws.readyState === 1) ws.send('K');
    stallChecks = 0;
    return;
  }
  let hasUnplayed = false;
  if (video.buffered.length) {
    const idx = video.buffered.length - 1;
    const end = video.buffered.end(idx);
    const start = video.buffered.start(idx);
    hasUnplayed = (end - video.currentTime) > 0.5;
    if (video.currentTime < start || (end - video.currentTime) > 2.2) {
      safeSeekLive(start, end, 'watchdog');
      if (video.paused) video.play().catch(() => {});
    }
  }
  if (!hasUnplayed || video.seeking || now - lastFrameRxTs > 2000) { stallChecks = 0; return; }
  if (video.currentTime === lastPlayCheckTime) {
    stallChecks++;
    if (stallChecks >= 3) resetMse('stall_watchdog');
  } else {
    lastPlayCheckTime = video.currentTime;
    stallChecks = 0;
  }
}, 1000);

// 5s telemetry heartbeat into Flywheel debug log
setInterval(() => {
  if (!ws || ws.readyState !== 1) return;
  let bufStr = 'empty', lagStr = '0';
  if (video.buffered.length) {
    const idx = video.buffered.length - 1;
    const s = video.buffered.start(idx);
    const e = video.buffered.end(idx);
    bufStr = `${s.toFixed(2)}..${e.toFixed(2)}(n=${video.buffered.length})`;
    lagStr = (e - video.currentTime).toFixed(2);
  }
  let decDelta = -1, dropDelta = -1;
  if (video.getVideoPlaybackQuality) {
    const pq = video.getVideoPlaybackQuality();
    decDelta = pq.totalVideoFrames - statLastDecoded;
    dropDelta = pq.droppedVideoFrames - statLastDropped;
    statLastDecoded = pq.totalVideoFrames;
    statLastDropped = pq.droppedVideoFrames;
  }
  sendLog(`stats ${vidW}x${vidH} rx=${statRxFrames}/5s keys=${statKeys} dec=${decDelta} drop=${dropDelta} ct=${video.currentTime.toFixed(2)} buf=${bufStr} lag=${lagStr} q=${queue.length} rate=${video.playbackRate.toFixed(2)} paused=${video.paused?1:0} seek=${video.seeking?1:0} ready=${video.readyState}`);
  statRxFrames = 0;
  statKeys = 0;
}, 5000);

function flushQueue() {
  if (!sb || !ms || ms.readyState !== 'open' || sb.updating || !queue.length) return;
  let chunk;
  if (queue.length === 1) {
    chunk = queue.shift();
  } else {
    let total = 0;
    for (const q of queue) total += q.length;
    chunk = new Uint8Array(total);
    let off = 0;
    for (const q of queue) { chunk.set(q, off); off += q.length; }
    queue.length = 0;
  }
  try {
    sb.appendBuffer(chunk);
  } catch (e) {
    if (e && e.name === 'QuotaExceededError' && video.buffered.length && !sb.updating) {
      try {
        const end = video.buffered.end(video.buffered.length - 1);
        sendLog(`quota_trim end=${end.toFixed(2)}`);
        sb.remove(0, Math.max(0, end - 2.0));
        queue.unshift(chunk);
        return;
      } catch (_) {}
    }
    resetMse('append_err_' + (e && e.name ? e.name : 'unknown'));
  }
}

function initMse(w, h) {
  vidW = w; vidH = h;
  const hex = (b) => b.toString(16).padStart(2, '0');
  const mime = `video/mp4; codecs="avc1.${hex(sps[1])}${hex(sps[2])}${hex(sps[3])}"`;
  sendLog(`initMse ${w}x${h} mime=${mime}`);
  const curMs = new MediaSource();
  ms = curMs;
  msUrl = URL.createObjectURL(curMs);
  video.src = msUrl;
  curMs.addEventListener('sourceopen', () => {
    if (ms !== curMs) return;
    const curSb = curMs.addSourceBuffer(mime);
    sb = curSb;
    curSb.mode = 'segments';
    curSb.addEventListener('updateend', () => {
      if (sb !== curSb || ms !== curMs) return;
      if (video.buffered.length) {
        const lastIdx = video.buffered.length - 1;
        const start = video.buffered.start(lastIdx);
        const end = video.buffered.end(lastIdx);
        const lag = end - video.currentTime;
        if (video.currentTime < start || lag > 1.8) {
          safeSeekLive(start, end, 'lag');
        } else if (lag > 0.35) {
          video.playbackRate = 1.08;
        } else if (lag < 0.15 && video.playbackRate !== 1.0) {
          video.playbackRate = 1.0;
        }
        if (video.paused) video.play().catch(() => {});
        // GOP-aligned trim (>18s): only remove strictly before a past keyframe
        if (end - start > 18 && !curSb.updating) {
          const safeCutoff = Math.min(video.currentTime - 2.0, end - 8.0);
          let trimTo = -1;
          for (let i = keyTimes.length - 1; i >= 0; i--) {
            if (keyTimes[i] <= safeCutoff && keyTimes[i] > start + 0.5) {
              trimTo = keyTimes[i];
              break;
            }
          }
          if (trimTo > 0) {
            keyTimes = keyTimes.filter(t => t >= trimTo);
            sendLog(`trim span=${(end-start).toFixed(1)}s to=${trimTo.toFixed(2)}`);
            try { curSb.remove(0, Math.max(0, trimTo - 0.05)); return; } catch (_) {}
          }
        }
      }
      flushQueue();
    });
    queue.push(buildInitSegment(sps, pps, w, h));
    flushQueue();
    video.play().catch(() => {});
  });
  inited = true;
}

function connect() {
  ws = new WebSocket(`ws://${location.host}/ws`);
  ws.binaryType = 'arraybuffer';
  ws.onopen = () => {
    statusEl.textContent = 'Connected â€” waiting for video...';
    sendLog('ws_open ua=' + navigator.userAgent.slice(0, 80));
    ws.send('K');
  };
  ws.onclose = () => { statusEl.textContent = 'Reconnecting...'; setTimeout(connect, 1500); };
  ws.onmessage = (ev) => {
    const dv = new DataView(ev.data);
    const flags = dv.getUint8(0);
    const w = dv.getUint16(1);
    const h = dv.getUint16(3);
    const ptsUs = Number(dv.getBigInt64(5));
    const payload = new Uint8Array(ev.data, 13);
    const nals = splitNals(payload);
    const vcl = [];
    for (const nal of nals) {
      const t = nal[0] & 0x1f;
      if (t === 7) sps = nal;
      else if (t === 8) pps = nal;
      else vcl.push(nal);
    }
    if (!inited && sps && pps) {
      initMse(w, h);
      statusEl.textContent = `Live ${w}x${h}`;
    }
    if (flags === 0 || !inited || !vcl.length) return;
    lastFrameRxTs = performance.now();
    statRxFrames++;
    const isKey = (flags === 1);
    if (isKey) statKeys++;
    if (!gotKey) {
      if (!isKey) return;
      gotKey = true;
      lastPtsUs = ptsUs;
    }
    let dur = 3000;
    if (lastPtsUs >= 0 && ptsUs > lastPtsUs) {
      dur = Math.max(1500, Math.min(4500, Math.round((ptsUs - lastPtsUs) * 0.09)));
    }
    lastPtsUs = ptsUs;
    let total = 0;
    for (const n of vcl) total += 4 + n.length;
    const avcc = new Uint8Array(total);
    let off = 0;
    for (const n of vcl) { avcc.set(u32(n.length), off); off += 4; avcc.set(n, off); off += n.length; }
    if (queue.length > 24) {
      sendLog(`queue_drop len=${queue.length} isKey=${isKey?1:0}`);
      queue = [];
      if (!isKey) {
        gotKey = false;
        if (ws && ws.readyState === 1) ws.send('K');
        return;
      }
    }
    if (isKey) keyTimes.push(dts / 90000);
    queue.push(buildFragment(seq++, dts, dur, avcc, isKey));
    dts += dur;
    flushQueue();
  };
}
connect();

function mapTouch(e) {
  const r = video.getBoundingClientRect();
  const nx = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width));
  const ny = Math.max(0, Math.min(1, (e.clientY - r.top) / r.height));
  return [nx.toFixed(4), ny.toFixed(4)];
}
let down = false;
stage.addEventListener('pointerdown', (e) => {
  if (e.target.closest && e.target.closest('#controls')) return;
  down = true;
  const [x, y] = mapTouch(e);
  if (ws && ws.readyState === 1) ws.send(`D,${x},${y}`);
});
stage.addEventListener('pointermove', (e) => {
  if (!down) return;
  const [x, y] = mapTouch(e);
  if (ws && ws.readyState === 1) ws.send(`M,${x},${y}`);
});
stage.addEventListener('pointerup', (e) => {
  if (!down) return;
  down = false;
  const [x, y] = mapTouch(e);
  if (ws && ws.readyState === 1) ws.send(`U,${x},${y}`);
});
stage.addEventListener('pointercancel', (e) => {
  if (!down) return;
  down = false;
  if (ws && ws.readyState === 1) ws.send('C,0,0');
});
</script>
</body>
</html>
""";
}

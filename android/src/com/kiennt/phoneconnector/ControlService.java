package com.kiennt.phoneconnector;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.app.KeyguardManager;
import android.content.*;
import android.graphics.*;
import android.hardware.HardwareBuffer;
import android.hardware.display.DisplayManager;
import android.net.Uri;
import android.os.*;
import android.util.Base64;
import android.util.DisplayMetrics;
import android.view.*;
import android.view.accessibility.*;
import android.widget.TextView;
import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.util.*;
import java.util.concurrent.*;

/** Holds a long poll to the server, runs the commands it returns, and sends each result with the next poll. */
public class ControlService extends AccessibilityService {
  static volatile ControlService me;
  static volatile String net = "Chưa bật trợ năng";
  static final int LONG_SIDE = 1400, MAX_NODES = 250;

  private final Handler ui = new Handler(Looper.getMainLooper());
  private final List<AccessibilityNodeInfo> nodes = new ArrayList<>();
  private volatile boolean alive;
  private volatile long lastEvent;
  private volatile HttpURLConnection conn;
  private PowerManager.WakeLock screen;
  private TextView pill;
  private final Runnable hidePill = () -> { if (pill != null) pill.setVisibility(View.GONE); };
  private float scale = 1; private int W, H;

  static SharedPreferences cfg(Context c) { return c.getSharedPreferences("cfg", MODE_PRIVATE); }
  static boolean on(Context c) { return cfg(c).getBoolean("on", true); }
  static class Fail extends Exception { Fail(String m) { super(m); } }

  // ---------- life cycle ----------
  @SuppressWarnings("deprecation")
  @Override protected void onServiceConnected() {
    screen = getSystemService(PowerManager.class).newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP, "phoneconnector:screen");
    screen.setReferenceCounted(false);
    alive = true; me = this;
    new Thread(this::loop, "link").start();
  }
  @Override public void onAccessibilityEvent(AccessibilityEvent e) { if (!getPackageName().equals(String.valueOf(e.getPackageName()))) lastEvent = SystemClock.uptimeMillis(); }
  @Override public void onInterrupt() {}
  @Override public void onDestroy() {
    alive = false; me = null; net = "Chưa bật trợ năng"; kick();
    if (pill != null) getSystemService(WindowManager.class).removeView(pill);
    if (screen != null && screen.isHeld()) screen.release();
    super.onDestroy();
  }
  /** Drops the open request so that a changed setting takes effect now. */
  void kick() { HttpURLConnection c = conn; if (c != null) new Thread(c::disconnect).start(); }
  static void setOn(Context c, boolean v) { cfg(c).edit().putBoolean("on", v).apply(); if (me != null) me.kick(); }

  // ---------- ChatGPT Voice in the background ----------
  static final String GPT = "com.openai.chatgpt";
  private volatile boolean starting;
  /** ChatGPT cannot start Voice hidden: open its Voice link, wait until it really listens, then go Home. Voice keeps running (its "Background conversations" setting). */
  void startVoice() {
    if (starting) return;
    starting = true;
    new Thread(() -> {
      try {
        if (!listening()) {
          startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://chatgpt.com/voice")).setPackage(GPT).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
          long end = SystemClock.uptimeMillis() + 45_000, since = 0;
          while (since == 0 || SystemClock.uptimeMillis() - since < 2000) { // 2 s without a break: the call is up, not just starting
            if (SystemClock.uptimeMillis() > end) { say("ChatGPT chưa bật được Voice. Xem màn hình ChatGPT."); return; }
            SystemClock.sleep(200);
            if (!listening()) since = 0; else if (since == 0) since = SystemClock.uptimeMillis();
          }
        }
        performGlobalAction(GLOBAL_ACTION_HOME); say("ChatGPT đang nghe. Bạn nói được rồi.");
      } catch (ActivityNotFoundException e) { say("Chưa cài ChatGPT trên máy này."); }
      finally { starting = false; }
    }, "voice").start();
  }
  /** Android hides which app records, but not that a voice call is using the microphone. */
  private boolean listening() {
    for (android.media.AudioRecordingConfiguration c : getSystemService(android.media.AudioManager.class).getActiveRecordingConfigurations())
      if (c.getClientAudioSource() == android.media.MediaRecorder.AudioSource.VOICE_COMMUNICATION) return true;
    return false;
  }
  private void say(String m) { ui.post(() -> android.widget.Toast.makeText(this, m, android.widget.Toast.LENGTH_LONG).show()); }

  // ---------- link to the server ----------
  static String post(HttpURLConnection c, String token, String body, int readMs) throws IOException {
    c.setRequestMethod("POST"); c.setDoOutput(true); c.setConnectTimeout(15000); c.setReadTimeout(readMs);
    c.setRequestProperty("Content-Type", "application/json"); c.setRequestProperty("User-Agent", "phone-connector");
    if (token != null) c.setRequestProperty("Authorization", "Bearer " + token);
    try (OutputStream o = c.getOutputStream()) { o.write(body.getBytes(StandardCharsets.UTF_8)); }
    int code = c.getResponseCode();
    if (code == 204) return null;
    if (code != 200) throw new IOException("HTTP " + code);
    try (InputStream i = c.getInputStream()) { return new String(i.readAllBytes(), StandardCharsets.UTF_8); }
  }

  private void loop() {
    final String hello = "{\"hello\":true}"; // answered at once, so the app can show that the link works
    String result = hello, lastId = ""; int wait = 1;
    while (alive) {
      String url = cfg(this).getString("url", null), token = cfg(this).getString("token", null);
      if (url == null || !on(this)) { net = url == null ? "Chưa ghép nối" : "Đang tạm dừng"; if (result.equals("{}")) result = hello; SystemClock.sleep(500); continue; }
      try {
        HttpURLConnection c = conn = (HttpURLConnection) new URL(url + "/device/poll").openConnection();
        String s = post(c, token, result, 75000);
        net = "Đã kết nối " + Uri.parse(url).getHost(); wait = 1;
        if (s == null) { result = "{}"; continue; }
        JSONObject cmd = new JSONObject(s);
        // The server repeats a command whose result it never got: answer again, do not run it twice.
        if (!cmd.getString("id").equals(lastId)) { lastId = cmd.getString("id"); result = execute(cmd).toString(); }
      } catch (Throwable e) {
        if (!alive) return;
        if (result.equals("{}")) result = hello;
        if (!on(this)) continue;
        boolean auth = "HTTP 401".equals(e.getMessage());
        net = auth ? "Cần ghép nối lại" : "Mất kết nối, đang thử lại (" + e.getMessage() + ")";
        SystemClock.sleep((auth ? 30 : wait) * 1000L); wait = Math.min(wait * 2, 30);
      }
    }
  }

  private JSONObject execute(JSONObject cmd) throws JSONException {
    JSONObject r = new JSONObject().put("id", cmd.getString("id")); long t0 = SystemClock.uptimeMillis();
    try {
      wake(); showPill();
      boolean raw = cmd.optBoolean("raw"); // used by the ready-made tools on the server: full tree, no fixed waiting
      try {
        if (!on(this)) throw new Fail("Người dùng vừa bấm dừng trên điện thoại.");
        if (cmd.has("type")) { one(cmd); if (raw) SystemClock.sleep(cmd.optInt("pause", 150)); else settle(500, 4000); }
      } catch (Fail | RuntimeException e) { r.put("error", String.valueOf(e.getMessage())); }
      if (raw) {
        long t1 = SystemClock.uptimeMillis(); JSONArray all = waitFor(cmd); long t2 = SystemClock.uptimeMillis();
        r.put("nodes", all).put("state", state()).put("w", W).put("h", H)
          .put("took", new JSONArray().put(t1 - t0).put(t2 - t1).put(reads).put(lastRead)); // ms: action, waiting + reading; number of reads, ms of the last one
        if (cmd.optBoolean("image")) try { r.put("image", shot()).put("scale", scale); } catch (Fail e) { r.put("image_error", e.getMessage()); }
        return r;
      }
      r.put("screen", tree()).put("state", state());
      if (cmd.optBoolean("image")) try { r.put("image", shot()); } catch (Fail e) { r.put("image_error", e.getMessage()); }
      r.put("size", Math.round(W * scale) + "x" + Math.round(H * scale));
    } catch (Exception e) { r.put("error", e.toString()); }
    return r;
  }

  private JSONObject state() throws JSONException {
    KeyguardManager k = getSystemService(KeyguardManager.class);
    AccessibilityNodeInfo a = getRootInActiveWindow();
    return new JSONObject().put("app", a == null ? "?" : String.valueOf(a.getPackageName()))
      .put("locked", k.isKeyguardLocked()).put("screen_on", getSystemService(PowerManager.class).isInteractive())
      .put("battery", getSystemService(BatteryManager.class).getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY))
      .put("device", Build.MANUFACTURER + " " + Build.MODEL + ", Android " + Build.VERSION.RELEASE)
      .put("time", new java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.US).format(new Date()));
  }

  // ---------- screen ----------
  private void wake() throws Fail {
    boolean off = !getSystemService(PowerManager.class).isInteractive();
    screen.acquire(120_000); // the screen stays on while ChatGPT thinks between two steps
    DisplayMetrics m = new DisplayMetrics();
    getSystemService(DisplayManager.class).getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(m);
    W = m.widthPixels; H = m.heightPixels; scale = Math.min(1f, LONG_SIDE / (float) Math.max(W, H));
    if (off) SystemClock.sleep(800);
    KeyguardManager k = getSystemService(KeyguardManager.class);
    if (k.isKeyguardLocked() && !k.isDeviceSecure()) { gesture(W / 2f, H * .8f, W / 2f, H * .2f, 250); SystemClock.sleep(700); }
  }
  private void settle(int quiet, int max) {
    long end = SystemClock.uptimeMillis() + max; SystemClock.sleep(quiet);
    while (SystemClock.uptimeMillis() < end && SystemClock.uptimeMillis() - lastEvent < quiet) SystemClock.sleep(50);
  }
  private void showPill() {
    ui.post(() -> {
      if (pill == null) {
        pill = new TextView(this); pill.setText("ChatGPT đang điều khiển · chạm để dừng");
        pill.setTextColor(Color.WHITE); pill.setTextSize(12); pill.setPadding(28, 8, 28, 8);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setColor(0xFFB91C1C); g.setCornerRadius(60); pill.setBackground(g);
        pill.setOnClickListener(v -> { setOn(this, false); pill.setVisibility(View.GONE); });
        WindowManager.LayoutParams p = new WindowManager.LayoutParams(-2, -2, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
          WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT);
        p.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        getSystemService(WindowManager.class).addView(pill, p);
      }
      pill.setVisibility(View.VISIBLE); ui.removeCallbacks(hidePill); ui.postDelayed(hidePill, 30_000);
    });
  }

  private String shot() throws Fail {
    for (int i = 0; ; i++) {
      CompletableFuture<Object> f = new CompletableFuture<>();
      takeScreenshot(Display.DEFAULT_DISPLAY, getMainExecutor(), new TakeScreenshotCallback() {
        @Override public void onSuccess(ScreenshotResult s) { f.complete(s); }
        @Override public void onFailure(int code) { f.complete(code); }
      });
      Object o;
      try { o = f.get(8, TimeUnit.SECONDS); } catch (Exception e) { throw new Fail("Chụp màn hình quá lâu"); }
      if (o instanceof ScreenshotResult) {
        ScreenshotResult s = (ScreenshotResult) o;
        try (HardwareBuffer b = s.getHardwareBuffer()) {
          Bitmap soft = Bitmap.wrapHardwareBuffer(b, s.getColorSpace()).copy(Bitmap.Config.ARGB_8888, false);
          ByteArrayOutputStream out = new ByteArrayOutputStream();
          Bitmap.createScaledBitmap(soft, Math.round(W * scale), Math.round(H * scale), true).compress(Bitmap.CompressFormat.JPEG, 65, out);
          return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP);
        }
      }
      if ((int) o == ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT && i < 5) { SystemClock.sleep(350); continue; }
      throw new Fail("Không chụp được màn hình (mã " + o + "; app có thể chặn chụp). Dùng danh sách phần tử.");
    }
  }

  private String tree() {
    nodes.clear(); StringBuilder out = new StringBuilder();
    for (AccessibilityWindowInfo w : getWindows()) { // top window first
      Rect b = new Rect(); w.getBoundsInScreen(b);
      if (w.getType() == AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY) continue;
      if (w.getType() == AccessibilityWindowInfo.TYPE_INPUT_METHOD) { out.append("(bàn phím đang mở)\n"); continue; }
      if (w.getType() == AccessibilityWindowInfo.TYPE_SYSTEM && b.height() < H * .3) continue; // status and navigation bars
      AccessibilityNodeInfo root = w.getRoot(); if (root == null) continue;
      out.append("== ").append(root.getPackageName()).append(w.getTitle() == null ? "" : " · " + w.getTitle()).append('\n');
      walk(root, out, false, 0);
    }
    if (nodes.size() >= MAX_NODES) out.append("(còn nữa, đã cắt bớt)\n");
    return out.toString();
  }
  // ---------- full tree for the ready-made tools ----------
  private final List<AccessibilityNodeInfo> raws = new ArrayList<>(); private int reads; private long lastRead;
  /** Reads until one node matches cmd.until (a regex on "id=…|text=…|desc=…|is=flags") or cmd.ms has passed. */
  private JSONArray waitFor(JSONObject cmd) throws JSONException {
    String u = cmd.optString("until"); java.util.regex.Pattern p = u.isEmpty() ? null : java.util.regex.Pattern.compile(u);
    long end = SystemClock.uptimeMillis() + Math.min(cmd.optInt("ms", 8000), 20_000);
    for (reads = 1; ; reads++) {
      long start = SystemClock.uptimeMillis(); JSONArray a = new JSONArray(); raws.clear();
      boolean hit = false;
      for (AccessibilityWindowInfo w : getWindows()) if (w.getType() == AccessibilityWindowInfo.TYPE_APPLICATION)
        hit |= full(Build.VERSION.SDK_INT >= 33 ? w.getRoot(AccessibilityNodeInfo.FLAG_PREFETCH_DESCENDANTS_HYBRID) : w.getRoot(), a, 0, p);
      lastRead = SystemClock.uptimeMillis() - start;
      if (p == null || hit || !on(this) || SystemClock.uptimeMillis() > end) return a;
      // Reading costs the app time while it loads, so read again only after it has changed something.
      long seen = lastEvent, limit = SystemClock.uptimeMillis() + 1000; SystemClock.sleep(150);
      while (lastEvent == seen && SystemClock.uptimeMillis() < limit) SystemClock.sleep(50);
    }
  }
  /** One node = [depth, id, text, desc, flags, x1, y1, x2, y2]; flags: c clickable, s scrollable, e editable, k checked, o off, i selected. */
  private boolean full(AccessibilityNodeInfo n, JSONArray out, int depth, java.util.regex.Pattern p) throws JSONException {
    if (n == null || depth > 80 || raws.size() >= 3000 || !n.isVisibleToUser()) return false;
    Rect b = new Rect(); n.getBoundsInScreen(b);
    String id = String.valueOf(n.getViewIdResourceName()), t = n.isPassword() || n.getText() == null ? "" : n.getText().toString(), d = n.getContentDescription() == null ? "" : n.getContentDescription().toString();
    id = id.equals("null") ? "" : id.substring(id.indexOf('/') + 1);
    String f = (n.isClickable() ? "c" : "") + (n.isScrollable() ? "s" : "") + (n.isEditable() ? "e" : "") + (n.isChecked() ? "k" : "") + (n.isEnabled() ? "" : "o") + (n.isSelected() ? "i" : "");
    out.put(new JSONArray().put(depth).put(id).put(t).put(d).put(f).put(b.left).put(b.top).put(b.right).put(b.bottom)); raws.add(n);
    boolean hit = p != null && p.matcher("id=" + id + "|text=" + t + "|desc=" + d + "|is=" + f).find();
    for (int i = 0; i < n.getChildCount(); i++) hit |= full(n.getChild(i), out, depth + 1, p);
    return hit;
  }

  private static boolean active(AccessibilityNodeInfo n) { return n.isImportantForAccessibility() && (n.isClickable() || n.isLongClickable() || n.isEditable() || n.isCheckable() || n.isScrollable()); }
  private static String own(AccessibilityNodeInfo n) {
    if (!n.isImportantForAccessibility()) return "";
    if (n.isPassword()) return "(ô mật khẩu)";
    CharSequence t = n.getText(), d = n.getContentDescription(), h = n.getHintText();
    String s = t != null && t.length() > 0 ? t.toString() : d != null && d.length() > 0 ? d.toString() : h == null ? "" : h.toString();
    return s.replaceAll("\\s+", " ").trim();
  }
  /** Text of the plain children, so that one button is one line. */
  private static void gather(AccessibilityNodeInfo n, StringBuilder s, int depth) {
    for (int i = 0; i < n.getChildCount() && s.length() <= 200 && depth < 30; i++) {
      AccessibilityNodeInfo c = n.getChild(i);
      if (c == null || !c.isVisibleToUser() || active(c)) continue;
      String t = own(c); if (!t.isEmpty() && s.indexOf(t) < 0) s.append(s.length() > 0 ? " | " : "").append(t);
      gather(c, s, depth + 1);
    }
  }
  private static String label(AccessibilityNodeInfo n) { StringBuilder s = new StringBuilder(own(n)); gather(n, s, 0); return s.toString(); }

  private void walk(AccessibilityNodeInfo n, StringBuilder out, boolean absorbed, int depth) {
    if (n == null || depth > 60 || nodes.size() >= MAX_NODES || !n.isVisibleToUser()) return;
    boolean act = active(n); String t = own(n);
    if (act) {
      absorbed = false;
      if (n.isClickable()) { String all = label(n); if (all.length() <= 200) { t = all; absorbed = true; } }
    }
    if (act || (!t.isEmpty() && !absorbed)) {
      Rect b = new Rect(); n.getBoundsInScreen(b);
      if (b.intersect(0, 0, W, H)) {
        out.append('[').append(nodes.size()).append("] \"").append(t.length() > 400 ? t.substring(0, 400) + "…" : t).append('"');
        nodes.add(n);
        if (n.isEditable()) out.append(" nhập");
        else if (n.isClickable()) out.append(" bấm");
        if (n.isScrollable()) out.append(" cuộn");
        if (n.isCheckable()) out.append(n.isChecked() ? " bật" : " tắt");
        if (n.isSelected()) out.append(" đang-chọn");
        if (n.isFocused()) out.append(" con-trỏ");
        if (!n.isEnabled()) out.append(" vô-hiệu");
        out.append(" @").append(Math.round(b.centerX() * scale)).append(',').append(Math.round(b.centerY() * scale)).append('\n');
      }
    }
    for (int i = 0; i < n.getChildCount(); i++) walk(n.getChild(i), out, absorbed, depth + 1);
  }

  // ---------- actions ----------
  private void one(JSONObject a) throws Exception {
    String type = a.getString("type");
    switch (type) {
      case "tap": case "long_press": {
        AccessibilityNodeInfo n = target(a); boolean hold = type.equals("long_press");
        float x, y;
        if (n != null) { Rect b = new Rect(); n.getBoundsInScreen(b); if (!b.intersect(0, 0, W, H)) throw new Fail("Phần tử nằm ngoài màn hình, hãy cuộn tới nó."); x = b.exactCenterX(); y = b.exactCenterY(); }
        else { x = px(a, "x"); y = px(a, "y"); }
        AccessibilityNodeInfo hit = clickable(n);
        if (!hold && hit != null && hit.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return;
        gesture(x, y, x, y, hold ? 800 : 60); return;
      }
      case "swipe": gesture(px(a, "x"), px(a, "y"), px(a, "x2"), px(a, "y2"), Math.max(50, Math.min(3000, a.optInt("ms", 300)))); return;
      case "scroll": {
        AccessibilityNodeInfo n = a.has("el") || a.has("node") ? target(a) : null; Rect b = new Rect(0, (int) (H * .15), W, (int) (H * .85));
        if (n != null) { Rect nb = new Rect(); n.getBoundsInScreen(nb); if (nb.intersect(0, 0, W, H)) b = nb; }
        float cx = b.exactCenterX(), cy = b.exactCenterY(), dx = b.width() * .35f, dy = b.height() * .35f;
        switch (a.optString("direction", "down")) {
          case "down": gesture(cx, cy + dy, cx, cy - dy, 400); return;
          case "up": gesture(cx, cy - dy, cx, cy + dy, 400); return;
          case "right": gesture(cx + dx, cy, cx - dx, cy, 400); return;
          default: gesture(cx - dx, cy, cx + dx, cy, 400); return;
        }
      }
      case "type": {
        AccessibilityNodeInfo n = target(a);
        if (n != null && !n.isFocused()) { n.performAction(AccessibilityNodeInfo.ACTION_CLICK); n.performAction(AccessibilityNodeInfo.ACTION_FOCUS); settle(300, 1500);
          AccessibilityNodeInfo f = findFocus(AccessibilityNodeInfo.FOCUS_INPUT); if (f != null && f.isEditable()) n = f; else n.refresh(); // a tap can open another field, as in Chrome
        }
        if (n == null || !n.isEditable()) n = findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
        if (n == null) throw new Fail("Chưa có ô nhập nào được chọn. Bấm vào ô nhập trước.");
        if (n.isPassword()) throw new Fail("Đây là ô mật khẩu. Hãy nhờ người dùng tự nhập trên điện thoại.");
        String text = a.optString("text"); Bundle b = new Bundle();
        b.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text);
        if (!n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, b)) {
          getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("", text));
          if (!n.performAction(AccessibilityNodeInfo.ACTION_PASTE)) throw new Fail("Ô này không nhận chữ.");
        }
        if (a.optBoolean("enter")) { SystemClock.sleep(200); n.refresh(); if (!n.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.getId())) throw new Fail("Đã nhập chữ nhưng không bấm được Enter."); }
        return;
      }
      case "page": { // one screen of a list, without a touch; fails at the end of the list
        if (!target(a).performAction(a.optString("direction").equals("up") ? AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD : AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)) throw new Fail("Hết danh sách.");
        return;
      }
      case "open": startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(a.getString("uri"))).setPackage(a.getString("app")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return;
      case "back": key(GLOBAL_ACTION_BACK); return;
      case "home": key(GLOBAL_ACTION_HOME); return;
      case "recents": key(GLOBAL_ACTION_RECENTS); return;
      case "notifications": key(GLOBAL_ACTION_NOTIFICATIONS); return;
      default: throw new Fail("Không có thao tác " + type);
    }
  }

  private void key(int k) throws Fail { if (!performGlobalAction(k)) throw new Fail("Không bấm được phím này."); }
  private float px(JSONObject a, String k) throws JSONException { return Math.max(1, Math.min((k.startsWith("x") ? W : H) - 2, (float) a.getDouble(k) / (a.optBoolean("raw") ? 1 : scale))); }
  /** el = number from the last screen, text = visible label; null when the action uses x,y or the focused field. */
  private AccessibilityNodeInfo target(JSONObject a) throws Exception {
    if (a.has("el") || a.has("node")) {
      List<AccessibilityNodeInfo> nodes = a.has("node") ? raws : this.nodes; int i = a.getInt(a.has("node") ? "node" : "el");
      if (i < 0 || i >= nodes.size() || !nodes.get(i).refresh() || !nodes.get(i).isVisibleToUser()) throw new Fail("Phần tử [" + i + "] không còn trên màn hình. Xem lại màn hình mới.");
      return nodes.get(i);
    }
    if (a.has("text") && !a.getString("type").equals("type")) {
      AccessibilityNodeInfo n = find(a.getString("text")); if (n == null) throw new Fail("Không thấy \"" + a.getString("text") + "\" trên màn hình."); return n;
    }
    return null;
  }
  private static String fold(String s) { return Normalizer.normalize(s, Normalizer.Form.NFD).replaceAll("\\p{M}", "").replace('đ', 'd').replace('Đ', 'D').toLowerCase(Locale.ROOT).trim(); }
  private AccessibilityNodeInfo find(String text) {
    tree(); String w = fold(text); AccessibilityNodeInfo part = null;
    for (AccessibilityNodeInfo n : nodes) { String t = fold(label(n)); if (t.equals(w)) return n; if (part == null && t.contains(w)) part = n; }
    return part;
  }
  private static AccessibilityNodeInfo clickable(AccessibilityNodeInfo n) { while (n != null && !n.isClickable()) n = n.getParent(); return n; }
  private void gesture(float x, float y, float x2, float y2, long ms) throws Fail {
    Path p = new Path(); p.moveTo(x, y); p.lineTo(x == x2 && y == y2 ? x + 1 : x2, y2);
    CompletableFuture<Boolean> f = new CompletableFuture<>();
    boolean sent = dispatchGesture(new GestureDescription.Builder().addStroke(new GestureDescription.StrokeDescription(p, 0, ms)).build(), new GestureResultCallback() {
      @Override public void onCompleted(GestureDescription g) { f.complete(true); }
      @Override public void onCancelled(GestureDescription g) { f.complete(false); }
    }, ui);
    try { if (sent && f.get(ms + 4000, TimeUnit.MILLISECONDS)) return; } catch (Exception ignored) {}
    throw new Fail("Thao tác chạm bị huỷ (có thể người dùng đang chạm màn hình).");
  }
}

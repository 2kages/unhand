package com.kiennt.phoneconnector;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.widget.*;
import org.json.JSONObject;
import java.net.*;

public class MainActivity extends Activity {
  private final Handler ui = new Handler(Looper.getMainLooper());
  private TextView status; private Switch on; private Button voice, access, battery;
  private final Runnable tick = new Runnable() { public void run() { refresh(); ui.postDelayed(this, 1000); } };

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.VERTICAL); l.setPadding(56, 56, 56, 56);
    voice = button(l, "Nói chuyện với ChatGPT", () -> { if (ControlService.me != null) ControlService.me.startVoice(); else Toast.makeText(this, "Bật trợ năng ở bước 1 trước đã.", Toast.LENGTH_LONG).show(); });
    voice.setTextSize(24); voice.setMinHeight(260);
    text(l, "Mở Voice của ChatGPT rồi tự ẩn, bạn cứ nói tiếp ở bất kỳ app nào. Tắt: bấm nút dừng trong thông báo của ChatGPT.", 14);
    status = text(l, "", 20);
    on = new Switch(this); on.setText("Cho phép ChatGPT điều khiển"); on.setTextSize(18); on.setPadding(0, 40, 0, 40);
    on.setOnClickListener(v -> ControlService.setOn(this, on.isChecked())); l.addView(on);
    access = button(l, "1. Bật trợ năng", () -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
    battery = button(l, "2. Cho chạy nền khi tắt màn hình", () -> startActivity(new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName()))));
    text(l, "Nếu Android báo \"Cài đặt bị hạn chế\" ở bước 1: mở Thông tin ứng dụng, bấm ⋮ ở góc trên, chọn \"Cho phép cài đặt bị hạn chế\", rồi làm lại bước 1.", 14);
    button(l, "Mở Thông tin ứng dụng", () -> startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName()))));
    ScrollView s = new ScrollView(this); s.setFitsSystemWindows(true); s.addView(l); setContentView(s);
    pair(getIntent());
  }
  private TextView text(LinearLayout l, String t, int size) { TextView v = new TextView(this); v.setText(t); v.setTextSize(size); v.setPadding(0, 16, 0, 16); l.addView(v); return v; }
  private Button button(LinearLayout l, String t, Runnable r) { Button v = new Button(this); v.setText(t); v.setAllCaps(false); v.setOnClickListener(x -> r.run()); l.addView(v); return v; }
  @Override protected void onResume() { super.onResume(); ui.post(tick); }
  @Override protected void onPause() { super.onPause(); ui.removeCallbacks(tick); }
  @Override protected void onNewIntent(Intent i) { super.onNewIntent(i); pair(i); }

  private void refresh() {
    boolean a = ControlService.me != null, p = getSystemService(PowerManager.class).isIgnoringBatteryOptimizations(getPackageName());
    status.setText(ControlService.cfg(this).contains("token") ? ControlService.net : "Chưa ghép nối. Hãy mở link ghép nối.");
    on.setChecked(ControlService.on(this));
    access.setText(a ? "1. Trợ năng: đã bật ✓" : "1. Bật trợ năng"); battery.setText(p ? "2. Chạy nền: đã bật ✓" : "2. Cho chạy nền khi tắt màn hình");
  }

  /** phoneconnector://pair?url=https://...&code=... Any web page can open this link, so the owner must agree to the host. */
  private void pair(Intent i) {
    Uri u = i.getData(); if (u == null || !"phoneconnector".equals(u.getScheme())) return;
    i.setData(null);
    String url = u.getQueryParameter("url"), code = u.getQueryParameter("code");
    if (url == null || code == null || !url.startsWith("https://")) return;
    new AlertDialog.Builder(this).setTitle("Ghép nối điện thoại?")
      .setMessage(Uri.parse(url).getHost() + "\n\nMáy chủ này sẽ xem được màn hình và điều khiển toàn bộ điện thoại. Chỉ đồng ý nếu bạn vừa tự tạo link này.")
      .setNegativeButton("Không", null)
      .setPositiveButton("Đồng ý", (d, w) -> new Thread(() -> {
        String msg;
        try {
          String r = ControlService.post((HttpURLConnection) new URL(url + "/device/pair").openConnection(), null, new JSONObject().put("code", code).toString(), 20000);
          ControlService.cfg(this).edit().putString("url", url).putString("token", new JSONObject(r).getString("token")).putBoolean("on", true).commit();
          if (ControlService.me != null) ControlService.me.kick();
          msg = "Đã ghép nối";
        } catch (Exception e) { msg = "Không ghép được: " + e.getMessage() + ". Hãy tạo mã mới."; }
        String m = msg; ui.post(() -> Toast.makeText(this, m, Toast.LENGTH_LONG).show());
      }).start()).show();
  }
}

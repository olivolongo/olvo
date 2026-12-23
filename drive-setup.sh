#!/bin/bash
set -e
PKG=android/app/src/main/java/com/olvo/pos
G=android/app/build.gradle
test -f debug.keystore
grep -q "olvo-signing" $G || cat >> $G <<'GR'

// olvo-signing
android {
    signingConfigs {
        debug {
            storeFile file("../../debug.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }
}
GR
grep -q play-services-auth $G || sed -i '0,/^dependencies {/s//dependencies {\n    implementation "com.google.android.gms:play-services-auth:21.2.0"/' $G
grep -q OlvoDrivePlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoDrivePlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java
cat > $PKG/OlvoDrivePlugin.java <<'EOF'
package com.olvo.pos;

import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.IntentSenderRequest;
import androidx.activity.result.contract.ActivityResultContracts;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.google.android.gms.auth.api.identity.AuthorizationRequest;
import com.google.android.gms.auth.api.identity.AuthorizationResult;
import com.google.android.gms.auth.api.identity.Identity;
import com.google.android.gms.common.api.Scope;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.Collections;
import java.util.Scanner;
import org.json.JSONArray;
import org.json.JSONObject;

@CapacitorPlugin(name = "OlvoDrive")
public class OlvoDrivePlugin extends Plugin {
  private static final String API = "https://www.googleapis.com/drive/v3/files";
  private ActivityResultLauncher<IntentSenderRequest> consent;
  private PluginCall waiting;

  @Override
  public void load() {
    consent = getActivity().registerForActivityResult(new ActivityResultContracts.StartIntentSenderForResult(), res -> {
      PluginCall call = waiting;
      waiting = null;
      if (call == null) return;
      try {
        AuthorizationResult r = Identity.getAuthorizationClient(getActivity()).getAuthorizationResultFromIntent(res.getData());
        send(call, r.getAccessToken());
      } catch (Exception e) {
        call.reject("Ruhusa ya Drive haikutolewa: " + e.getMessage());
      }
    });
  }

  @PluginMethod
  public void upload(PluginCall call) {
    AuthorizationRequest req = AuthorizationRequest.builder()
      .setRequestedScopes(Collections.singletonList(new Scope("https://www.googleapis.com/auth/drive.file")))
      .build();
    Identity.getAuthorizationClient(getActivity()).authorize(req)
      .addOnSuccessListener(r -> {
        if (!r.hasResolution()) {
          send(call, r.getAccessToken());
        } else if (call.getBoolean("interactive", false)) {
          waiting = call;
          consent.launch(new IntentSenderRequest.Builder(r.getPendingIntent().getIntentSender()).build());
        } else {
          call.reject("Gusa Hifadhi Sasa ili uruhusu Drive");
        }
      })
      .addOnFailureListener(e -> call.reject("Drive: " + e.getMessage()));
  }

  private void send(PluginCall call, String token) {
    new Thread(() -> {
      try {
        String name = call.getString("name");
        String data = call.getString("data");
        String folder = find(token, "name='Olvo POS Backups' and mimeType='application/vnd.google-apps.folder'");
        if (folder == null) {
          folder = create(token, new JSONObject().put("name", "Olvo POS Backups").put("mimeType", "application/vnd.google-apps.folder"));
        }
        String id = find(token, "name='" + name + "' and '" + folder + "' in parents");
        if (id == null) {
          id = create(token, new JSONObject().put("name", name).put("parents", new JSONArray().put(folder)));
        }
        http(token, "PATCH", "https://www.googleapis.com/upload/drive/v3/files/" + id + "?uploadType=media", data);
        call.resolve();
      } catch (Exception e) {
        call.reject("Drive: " + e.getMessage());
      }
    }).start();
  }

  private String find(String token, String q) throws Exception {
    String url = API + "?q=" + URLEncoder.encode(q + " and trashed=false", "UTF-8");
    JSONArray files = new JSONObject(http(token, "GET", url, null)).getJSONArray("files");
    return files.length() > 0 ? files.getJSONObject(0).getString("id") : null;
  }

  private String create(String token, JSONObject meta) throws Exception {
    return new JSONObject(http(token, "POST", API, meta.toString())).getString("id");
  }

  private String http(String token, String method, String url, String body) throws Exception {
    HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
    c.setConnectTimeout(20000);
    c.setReadTimeout(60000);
    c.setRequestProperty("Authorization", "Bearer " + token);
    if (method.equals("PATCH")) {
      c.setRequestMethod("POST");
      c.setRequestProperty("X-HTTP-Method-Override", "PATCH");
    } else {
      c.setRequestMethod(method);
    }
    if (body != null) {
      c.setDoOutput(true);
      c.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
      try (OutputStream o = c.getOutputStream()) {
        o.write(body.getBytes("UTF-8"));
      }
    }
    int code = c.getResponseCode();
    InputStream in = code < 400 ? c.getInputStream() : c.getErrorStream();
    String out = "";
    if (in != null) {
      try (Scanner s = new Scanner(in, "UTF-8").useDelimiter("\\A")) {
        out = s.hasNext() ? s.next() : "";
      }
    }
    if (code >= 400) throw new Exception("HTTP " + code + " " + out);
    return out;
  }
}
EOF

M=android/app/src/main/AndroidManifest.xml
grep -q REQUEST_INSTALL_PACKAGES $M || sed -i 's#<uses-permission android:name="android.permission.INTERNET" />#&\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />#' $M
sed -i "s/versionCode [0-9]*/versionCode ${GITHUB_RUN_NUMBER:-1}/;s/versionName \"[^\"]*\"/versionName \"1.${GITHUB_RUN_NUMBER:-1}\"/" $G
grep -q OlvoUpdatePlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoUpdatePlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java
cat > $PKG/OlvoUpdatePlugin.java <<'EOF'
package com.olvo.pos;

import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import androidx.core.content.FileProvider;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;

@CapacitorPlugin(name = "OlvoUpdate")
public class OlvoUpdatePlugin extends Plugin {
  @PluginMethod
  public void version(PluginCall call) {
    try {
      Context c = getContext();
      android.content.pm.PackageInfo p = c.getPackageManager().getPackageInfo(c.getPackageName(), 0);
      long v = Build.VERSION.SDK_INT >= 28 ? p.getLongVersionCode() : p.versionCode;
      JSObject r = new JSObject();
      r.put("code", v);
      call.resolve(r);
    } catch (Exception e) {
      call.reject(e.getMessage());
    }
  }

  @PluginMethod
  public void install(PluginCall call) {
    final String url = call.getString("url");
    new Thread(() -> {
      try {
        Context c = getContext();
        if (Build.VERSION.SDK_INT >= 26 && !c.getPackageManager().canRequestPackageInstalls()) {
          Intent s = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + c.getPackageName()));
          s.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
          c.startActivity(s);
          call.reject("Ruhusa ya kusakinisha: washa kisha jaribu tena");
          return;
        }
        File f = new File(c.getCacheDir(), "update.apk");
        HttpURLConnection h = (HttpURLConnection) new URL(url).openConnection();
        h.setConnectTimeout(20000);
        h.setReadTimeout(120000);
        try (InputStream in = h.getInputStream(); FileOutputStream out = new FileOutputStream(f)) {
          byte[] b = new byte[16384];
          int n;
          while ((n = in.read(b)) > 0) out.write(b, 0, n);
        }
        Uri u = FileProvider.getUriForFile(c, c.getPackageName() + ".fileprovider", f);
        Intent i = new Intent(Intent.ACTION_VIEW);
        i.setDataAndType(u, "application/vnd.android.package-archive");
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
        c.startActivity(i);
        call.resolve();
      } catch (Exception e) {
        call.reject("Kupakua kumeshindwa: " + e.getMessage());
      }
    }).start();
  }
}
EOF

grep -q "BLUETOOTH_CONNECT" $M || sed -i 's#<uses-permission android:name="android.permission.INTERNET" />#&\n    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />\n    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />\n    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />#' $M
grep -q OlvoBtPlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoBtPlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java
cat > $PKG/OlvoBtPlugin.java <<'EOF'
package com.olvo.pos;

import android.Manifest;
import android.annotation.SuppressLint;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothSocket;
import android.os.Build;
import android.util.Base64;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import java.io.OutputStream;
import java.util.UUID;

@SuppressLint("MissingPermission")
@CapacitorPlugin(name = "OlvoBt", permissions = {@Permission(alias = "bt", strings = {Manifest.permission.BLUETOOTH_CONNECT})})
public class OlvoBtPlugin extends Plugin {
  private static final UUID SPP = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB");

  private boolean needPerm() {
    return Build.VERSION.SDK_INT >= 31 && getPermissionState("bt") != PermissionState.GRANTED;
  }

  @PluginMethod
  public void list(PluginCall call) {
    if (needPerm()) { requestPermissionForAlias("bt", call, "permList"); return; }
    doList(call);
  }

  @PluginMethod
  public void print(PluginCall call) {
    if (needPerm()) { requestPermissionForAlias("bt", call, "permPrint"); return; }
    doPrint(call);
  }

  @PermissionCallback
  private void permList(PluginCall call) {
    if (needPerm()) call.reject("Ruhusa ya Bluetooth imekataliwa"); else doList(call);
  }

  @PermissionCallback
  private void permPrint(PluginCall call) {
    if (needPerm()) call.reject("Ruhusa ya Bluetooth imekataliwa"); else doPrint(call);
  }

  private void doList(PluginCall call) {
    BluetoothAdapter a = BluetoothAdapter.getDefaultAdapter();
    if (a == null || !a.isEnabled()) { call.reject("Washa Bluetooth kwanza"); return; }
    JSArray arr = new JSArray();
    for (BluetoothDevice d : a.getBondedDevices()) {
      JSObject o = new JSObject();
      o.put("n", d.getName() == null ? "" : d.getName());
      o.put("mac", d.getAddress());
      arr.put(o);
    }
    JSObject r = new JSObject();
    r.put("devices", arr);
    call.resolve(r);
  }

  private void doPrint(PluginCall call) {
    final String mac = call.getString("mac");
    final String data = call.getString("data");
    new Thread(() -> {
      BluetoothSocket s = null;
      try {
        BluetoothAdapter a = BluetoothAdapter.getDefaultAdapter();
        if (a == null || !a.isEnabled()) throw new Exception("Washa Bluetooth kwanza");
        a.cancelDiscovery();
        BluetoothDevice d = a.getRemoteDevice(mac);
        try {
          s = d.createRfcommSocketToServiceRecord(SPP);
          s.connect();
        } catch (Exception e1) {
          try { if (s != null) s.close(); } catch (Exception ignore) {}
          s = d.createInsecureRfcommSocketToServiceRecord(SPP);
          s.connect();
        }
        byte[] b = Base64.decode(data, Base64.DEFAULT);
        OutputStream o = s.getOutputStream();
        for (int i = 0; i < b.length; i += 512) {
          o.write(b, i, Math.min(512, b.length - i));
          o.flush();
          Thread.sleep(40);
        }
        Thread.sleep(500);
        call.resolve();
      } catch (Exception e) {
        call.reject("Printer: " + e.getMessage());
      } finally {
        try { if (s != null) s.close(); } catch (Exception ignore) {}
      }
    }).start();
  }
}
EOF

grep -q play-services-code-scanner $G || sed -i '0,/^dependencies {/s//dependencies {\n    implementation "com.google.android.gms:play-services-code-scanner:16.1.0"/' $G
grep -q OlvoScanPlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoScanPlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java
cat > $PKG/OlvoScanPlugin.java <<'EOF'
package com.olvo.pos;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.google.mlkit.vision.barcode.common.Barcode;
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions;
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning;

@CapacitorPlugin(name = "OlvoScan")
public class OlvoScanPlugin extends Plugin {
  @PluginMethod
  public void scan(PluginCall call) {
    GmsBarcodeScannerOptions o = new GmsBarcodeScannerOptions.Builder()
      .setBarcodeFormats(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E,
        Barcode.FORMAT_CODE_128, Barcode.FORMAT_CODE_39, Barcode.FORMAT_ITF, Barcode.FORMAT_QR_CODE)
      .build();
    GmsBarcodeScanning.getClient(getActivity(), o).startScan()
      .addOnSuccessListener(b -> {
        JSObject r = new JSObject();
        r.put("code", b.getRawValue() == null ? "" : b.getRawValue());
        call.resolve(r);
      })
      .addOnCanceledListener(() -> call.reject("Umeghairi"))
      .addOnFailureListener(e -> call.reject(String.valueOf(e.getMessage())));
  }
}
EOF

grep -q RECEIVE_SMS $M || sed -i 's#<uses-permission android:name="android.permission.INTERNET" />#&\n    <uses-permission android:name="android.permission.RECEIVE_SMS" />#' $M
grep -q OlvoSmsReceiver $M || sed -i 's#</application>#    <receiver android:name=".OlvoSmsReceiver" android:exported="true" android:permission="android.permission.BROADCAST_SMS"><intent-filter><action android:name="android.provider.Telephony.SMS_RECEIVED" /></intent-filter></receiver>\n    </application>#' $M
grep -q OlvoSmsInPlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoSmsInPlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java
cat > $PKG/OlvoSmsReceiver.java <<'EOF'
package com.olvo.pos;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.provider.Telephony;
import android.telephony.SmsMessage;
import org.json.JSONArray;
import org.json.JSONObject;

public class OlvoSmsReceiver extends BroadcastReceiver {
  @Override
  public void onReceive(Context c, Intent i) {
    try {
      SmsMessage[] ms = Telephony.Sms.Intents.getMessagesFromIntent(i);
      if (ms == null || ms.length == 0) return;
      StringBuilder sb = new StringBuilder();
      for (SmsMessage m : ms) sb.append(m.getMessageBody());
      String b = sb.toString();
      String l = b.toLowerCase();
      boolean pay = (l.contains("tsh") || l.contains("tzs")) && (l.contains("umepokea") || l.contains("received") || l.contains("imepokelewa") || l.contains("umepokelewa"));
      if (!pay) return;
      SharedPreferences p = c.getSharedPreferences("olvo_sms", 0);
      JSONArray a = new JSONArray(p.getString("q", "[]"));
      a.put(new JSONObject().put("from", ms[0].getOriginatingAddress()).put("body", b).put("t", System.currentTimeMillis()));
      p.edit().putString("q", a.toString()).apply();
      notifyUser(c);
    } catch (Exception e) {
    }
  }

  private void notifyUser(Context c) {
    NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
    if (nm == null) return;
    Notification.Builder nb;
    if (Build.VERSION.SDK_INT >= 26) {
      nm.createNotificationChannel(new NotificationChannel("olvo_pay", "Malipo ya simu", NotificationManager.IMPORTANCE_DEFAULT));
      nb = new Notification.Builder(c, "olvo_pay");
    } else {
      nb = new Notification.Builder(c);
    }
    Intent li = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
    int fl = Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT : PendingIntent.FLAG_UPDATE_CURRENT;
    nb.setSmallIcon(android.R.drawable.stat_notify_chat).setContentTitle("Olvo POS").setContentText("Malipo mapya ya simu yamepokelewa").setAutoCancel(true);
    if (li != null) nb.setContentIntent(PendingIntent.getActivity(c, 0, li, fl));
    nm.notify((int) (System.currentTimeMillis() % 100000), nb.build());
  }
}
EOF
cat > $PKG/OlvoSmsInPlugin.java <<'EOF'
package com.olvo.pos;

import android.Manifest;
import android.content.Context;
import android.content.SharedPreferences;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import org.json.JSONArray;

@CapacitorPlugin(name = "OlvoSmsIn", permissions = {@Permission(alias = "rcv", strings = {Manifest.permission.RECEIVE_SMS})})
public class OlvoSmsInPlugin extends Plugin {
  @PluginMethod
  public void request(PluginCall call) {
    if (getPermissionState("rcv") == PermissionState.GRANTED) {
      done(call);
      return;
    }
    requestPermissionForAlias("rcv", call, "rcvCb");
  }

  @PermissionCallback
  private void rcvCb(PluginCall call) {
    done(call);
  }

  private void done(PluginCall call) {
    JSObject r = new JSObject();
    r.put("granted", getPermissionState("rcv") == PermissionState.GRANTED);
    call.resolve(r);
  }

  @PluginMethod
  public void pending(PluginCall call) {
    try {
      SharedPreferences p = getContext().getSharedPreferences("olvo_sms", Context.MODE_PRIVATE);
      String q = p.getString("q", "[]");
      p.edit().putString("q", "[]").apply();
      JSObject r = new JSObject();
      r.put("items", new JSArray(new JSONArray(q).toString()));
      call.resolve(r);
    } catch (Exception e) {
      call.reject(String.valueOf(e.getMessage()));
    }
  }
}
EOF

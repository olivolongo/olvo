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

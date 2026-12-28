#!/bin/bash
# Backup ya Drive inayoendelea hata app ikifungwa
set -e
PKG=android/app/src/main/java/com/olvo/pos
G=android/app/build.gradle
grep -q work-runtime $G || sed -i '0,/^dependencies {/s//dependencies {\n    implementation "androidx.work:work-runtime:2.9.1"/' $G
grep -q OlvoBgPlugin $PKG/MainActivity.java || sed -i 's#super.onCreate(savedInstanceState);#registerPlugin(OlvoBgPlugin.class);\n    super.onCreate(savedInstanceState);#' $PKG/MainActivity.java

cat > $PKG/OlvoBgPlugin.java <<'EOF'
package com.olvo.pos;

import android.content.Context;
import androidx.work.Constraints;
import androidx.work.Data;
import androidx.work.ExistingWorkPolicy;
import androidx.work.NetworkType;
import androidx.work.OneTimeWorkRequest;
import androidx.work.WorkManager;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.File;
import java.io.FileOutputStream;

@CapacitorPlugin(name = "OlvoBg")
public class OlvoBgPlugin extends Plugin {
  @PluginMethod
  public void queue(PluginCall call) {
    try {
      Context c = getContext();
      File tmp = new File(c.getFilesDir(), "bg-backup.tmp");
      try (FileOutputStream o = new FileOutputStream(tmp)) {
        o.write(call.getString("data").getBytes("UTF-8"));
      }
      if (!tmp.renameTo(new File(c.getFilesDir(), "bg-backup.json"))) throw new Exception("Faili halikuhifadhiwa");
      Data d = new Data.Builder()
        .putString("name", call.getString("name"))
        .putString("snap", call.getString("snap"))
        .build();
      OneTimeWorkRequest w = new OneTimeWorkRequest.Builder(OlvoBgWorker.class)
        .setInputData(d)
        .setConstraints(new Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
        .build();
      WorkManager.getInstance(c).enqueueUniqueWork("olvo-drive", ExistingWorkPolicy.REPLACE, w);
      call.resolve();
    } catch (Exception e) {
      call.reject(e.getMessage());
    }
  }

  @PluginMethod
  public void status(PluginCall call) {
    JSObject r = new JSObject();
    r.put("snap", getContext().getSharedPreferences("olvo-bg", Context.MODE_PRIVATE).getString("snap", "0"));
    call.resolve(r);
  }
}
EOF

cat > $PKG/OlvoBgWorker.java <<'EOF'
package com.olvo.pos;

import android.content.Context;
import androidx.work.Worker;
import androidx.work.WorkerParameters;
import com.google.android.gms.auth.api.identity.AuthorizationRequest;
import com.google.android.gms.auth.api.identity.AuthorizationResult;
import com.google.android.gms.auth.api.identity.Identity;
import com.google.android.gms.common.api.Scope;
import com.google.android.gms.tasks.Tasks;
import java.io.File;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.file.Files;
import java.util.Collections;
import java.util.Scanner;
import java.util.concurrent.TimeUnit;
import org.json.JSONArray;
import org.json.JSONObject;

public class OlvoBgWorker extends Worker {
  private static final String API = "https://www.googleapis.com/drive/v3/files";

  public OlvoBgWorker(Context c, WorkerParameters p) { super(c, p); }

  @Override
  public Result doWork() {
    try {
      File f = new File(getApplicationContext().getFilesDir(), "bg-backup.json");
      String name = getInputData().getString("name");
      if (!f.exists() || name == null) return Result.failure();
      AuthorizationRequest req = AuthorizationRequest.builder()
        .setRequestedScopes(Collections.singletonList(new Scope("https://www.googleapis.com/auth/drive.file")))
        .build();
      AuthorizationResult a = Tasks.await(Identity.getAuthorizationClient(getApplicationContext()).authorize(req), 30, TimeUnit.SECONDS);
      if (a.hasResolution()) return Result.failure();
      String t = a.getAccessToken();
      String folder = find(t, "name='Olvo POS Backups' and mimeType='application/vnd.google-apps.folder'");
      if (folder == null) folder = create(t, new JSONObject().put("name", "Olvo POS Backups").put("mimeType", "application/vnd.google-apps.folder"));
      String id = find(t, "name='" + name + "' and '" + folder + "' in parents");
      if (id == null) id = create(t, new JSONObject().put("name", name).put("parents", new JSONArray().put(folder)));
      http(t, "PATCH", "https://www.googleapis.com/upload/drive/v3/files/" + id + "?uploadType=media", Files.readAllBytes(f.toPath()));
      getApplicationContext().getSharedPreferences("olvo-bg", Context.MODE_PRIVATE).edit().putString("snap", getInputData().getString("snap")).apply();
      return Result.success();
    } catch (Exception e) {
      return getRunAttemptCount() < 5 ? Result.retry() : Result.failure();
    }
  }

  private String find(String t, String q) throws Exception {
    String url = API + "?q=" + URLEncoder.encode(q + " and trashed=false", "UTF-8");
    JSONArray files = new JSONObject(http(t, "GET", url, null)).getJSONArray("files");
    return files.length() > 0 ? files.getJSONObject(0).getString("id") : null;
  }

  private String create(String t, JSONObject meta) throws Exception {
    return new JSONObject(http(t, "POST", API, meta.toString().getBytes("UTF-8"))).getString("id");
  }

  private String http(String t, String method, String url, byte[] body) throws Exception {
    HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
    c.setConnectTimeout(20000);
    c.setReadTimeout(60000);
    c.setRequestProperty("Authorization", "Bearer " + t);
    if (method.equals("PATCH")) {
      c.setRequestMethod("POST");
      c.setRequestProperty("X-HTTP-Method-Override", "PATCH");
    } else {
      c.setRequestMethod(method);
    }
    if (body != null) {
      c.setDoOutput(true);
      c.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
      try (OutputStream o = c.getOutputStream()) { o.write(body); }
    }
    int code = c.getResponseCode();
    InputStream in = code < 400 ? c.getInputStream() : c.getErrorStream();
    String out = "";
    if (in != null) {
      try (Scanner s = new Scanner(in, "UTF-8").useDelimiter("\\A")) { out = s.hasNext() ? s.next() : ""; }
    }
    if (code >= 400) throw new Exception("HTTP " + code);
    return out;
  }
}
EOF

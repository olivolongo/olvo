#!/bin/bash
set -e
PKG=android/app/src/main/java/com/olvo/pos
mkdir -p $PKG
cat > $PKG/OlvoSmsPlugin.java <<'EOF'
package com.olvo.pos;

import android.Manifest;
import android.os.Build;
import android.telephony.SmsManager;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import java.util.ArrayList;

@CapacitorPlugin(name = "OlvoSms", permissions = {@Permission(alias = "sms", strings = {Manifest.permission.SEND_SMS})})
public class OlvoSmsPlugin extends Plugin {
  @PluginMethod
  public void send(PluginCall call) {
    if (getPermissionState("sms") != PermissionState.GRANTED) {
      requestPermissionForAlias("sms", call, "smsPerm");
      return;
    }
    doSend(call);
  }

  @PermissionCallback
  private void smsPerm(PluginCall call) {
    if (getPermissionState("sms") == PermissionState.GRANTED) {
      doSend(call);
    } else {
      call.reject("Ruhusa ya SMS imekataliwa");
    }
  }

  private void doSend(PluginCall call) {
    String to = call.getString("to");
    String text = call.getString("text");
    if (to == null || text == null) {
      call.reject("Namba au ujumbe haupo");
      return;
    }
    try {
      SmsManager sm = Build.VERSION.SDK_INT >= 31 ? getContext().getSystemService(SmsManager.class) : SmsManager.getDefault();
      ArrayList<String> parts = sm.divideMessage(text);
      sm.sendMultipartTextMessage(to, null, parts, null, null);
      call.resolve();
    } catch (Exception e) {
      call.reject("SMS haikutumwa: " + e.getMessage());
    }
  }
}
EOF
cat > $PKG/OlvoCameraPlugin.java <<'EOF'
package com.olvo.pos;

import android.Manifest;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

@CapacitorPlugin(name = "OlvoCamera", permissions = {@Permission(alias = "camera", strings = {Manifest.permission.CAMERA})})
public class OlvoCameraPlugin extends Plugin {
  @PluginMethod
  public void request(PluginCall call) {
    if (getPermissionState("camera") == PermissionState.GRANTED) {
      JSObject r = new JSObject();
      r.put("granted", true);
      call.resolve(r);
      return;
    }
    requestPermissionForAlias("camera", call, "camPerm");
  }

  @PermissionCallback
  private void camPerm(PluginCall call) {
    JSObject r = new JSObject();
    r.put("granted", getPermissionState("camera") == PermissionState.GRANTED);
    call.resolve(r);
  }
}
EOF
cat > $PKG/OlvoPrintPlugin.java <<'EOF'
package com.olvo.pos;

import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintManager;
import android.webkit.WebView;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "OlvoPrint")
public class OlvoPrintPlugin extends Plugin {
  @PluginMethod
  public void printPage(PluginCall call) {
    getActivity().runOnUiThread(new Runnable() {
      @Override
      public void run() {
        try {
          WebView wv = getBridge().getWebView();
          PrintManager pm = (PrintManager) getActivity().getSystemService(Context.PRINT_SERVICE);
          String job = "Risiti";
          PrintDocumentAdapter adapter = wv.createPrintDocumentAdapter(job);
          pm.print(job, adapter, new PrintAttributes.Builder().build());
          call.resolve();
        } catch (Exception e) {
          call.reject("Kuchapisha kumeshindwa: " + e.getMessage());
        }
      }
    });
  }

  @PluginMethod
  public void open(PluginCall call) {
    String data = call.getString("data");
    if (data == null) {
      call.reject("Hakuna data ya kuchapisha");
      return;
    }
    try {
      Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse("rawbt:base64," + data));
      i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
      getContext().startActivity(i);
      call.resolve();
    } catch (ActivityNotFoundException e) {
      call.reject("RawBT haijawekwa kwenye simu");
    } catch (Exception e) {
      call.reject("Kuchapisha kumeshindwa: " + e.getMessage());
    }
  }
}
EOF
cat > $PKG/OlvoContactsPlugin.java <<'EOF'
package com.olvo.pos;

import android.Manifest;
import android.database.Cursor;
import android.provider.ContactsContract;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

@CapacitorPlugin(name = "OlvoContacts", permissions = {@Permission(alias = "contacts", strings = {Manifest.permission.READ_CONTACTS})})
public class OlvoContactsPlugin extends Plugin {
  @PluginMethod
  public void list(PluginCall call) {
    if (getPermissionState("contacts") != PermissionState.GRANTED) {
      requestPermissionForAlias("contacts", call, "ctPerm");
      return;
    }
    doList(call);
  }

  @PermissionCallback
  private void ctPerm(PluginCall call) {
    if (getPermissionState("contacts") == PermissionState.GRANTED) {
      doList(call);
    } else {
      call.reject("Ruhusa ya Contacts imekataliwa");
    }
  }

  private String str(Cursor c, int i) {
    if (i < 0) return "";
    String s = c.getString(i);
    return s == null ? "" : s;
  }

  private void doList(PluginCall call) {
    Cursor c = null;
    try {
      JSArray arr = new JSArray();
      c = getContext().getContentResolver().query(
        ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
        new String[]{ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER},
        null, null, ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC");
      if (c != null) {
        int ni = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME);
        int pi = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER);
        while (c.moveToNext()) {
          JSObject o = new JSObject();
          o.put("n", str(c, ni));
          o.put("p", str(c, pi));
          arr.put(o);
        }
      }
      JSObject r = new JSObject();
      r.put("contacts", arr);
      call.resolve(r);
    } catch (Exception e) {
      call.reject("Imeshindwa kusoma contacts: " + e.getMessage());
    } finally {
      if (c != null) c.close();
    }
  }
}
EOF
cat > $PKG/MainActivity.java <<'EOF'
package com.olvo.pos;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
  @Override
  public void onCreate(Bundle savedInstanceState) {
    registerPlugin(OlvoSmsPlugin.class);
    registerPlugin(OlvoCameraPlugin.class);
    registerPlugin(OlvoPrintPlugin.class);
    registerPlugin(OlvoContactsPlugin.class);
    super.onCreate(savedInstanceState);
  }
}
EOF
# Permissions: SMS (direct sending) and camera (barcode scanner / photos)
M=android/app/src/main/AndroidManifest.xml
sed -i 's#<uses-permission android:name="android.permission.INTERNET" />#&\n    <uses-permission android:name="android.permission.SEND_SMS" />\n    <uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.READ_CONTACTS" />\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n    <uses-feature android:name="android.hardware.camera" android:required="false" />#' $M
grep -n "SEND_SMS\|CAMERA\|hardware.camera" $M
cd "$GITHUB_WORKSPACE"
mkdir -p assets
cp logo.png assets/
npx --yes @capacitor/assets generate --android
bash drive-setup.sh
bash bg-setup.sh
bash share-setup.sh
bash notif-setup.sh

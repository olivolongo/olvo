#!/bin/bash
# OLVO POS: muhtasari wa jioni hata app ikiwa imefungwa
set -e
python3 - <<'PY'
import glob,re
main=glob.glob('android/app/src/main/java/**/MainActivity.java',recursive=True)[0]
open(main.replace('MainActivity','OlvoDailyPlugin'),'w').write('''package com.olvo.pos;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import androidx.core.app.ActivityCompat;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "OlvoDaily")
public class OlvoDailyPlugin extends Plugin {
  @Override
  public void load() {
    if (Build.VERSION.SDK_INT >= 33)
      ActivityCompat.requestPermissions(getActivity(), new String[]{"android.permission.POST_NOTIFICATIONS"}, 7301);
  }

  @PluginMethod
  public void set(PluginCall call) {
    Context c = getContext();
    Intent i = new Intent(c, OlvoDailyReceiver.class);
    i.putExtra("title", call.getString("title", "OLVO POS"));
    i.putExtra("text", call.getString("text", ""));
    int f = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0);
    PendingIntent p = PendingIntent.getBroadcast(c, 7301, i, f);
    AlarmManager a = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
    long at = call.getData().optLong("at");
    if (Build.VERSION.SDK_INT >= 23) a.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p);
    else a.set(AlarmManager.RTC_WAKEUP, at, p);
    call.resolve();
  }
}
''')
open(main.replace('MainActivity','OlvoDailyReceiver'),'w').write('''package com.olvo.pos;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import androidx.core.app.NotificationCompat;

public class OlvoDailyReceiver extends BroadcastReceiver {
  @Override
  public void onReceive(Context c, Intent i) {
    NotificationManager m = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
    if (Build.VERSION.SDK_INT >= 26)
      m.createNotificationChannel(new NotificationChannel("olvo_daily", "Muhtasari wa jioni", NotificationManager.IMPORTANCE_DEFAULT));
    Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
    int f = Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0;
    String t = i.getStringExtra("text");
    m.notify(7301, new NotificationCompat.Builder(c, "olvo_daily")
      .setSmallIcon(c.getApplicationInfo().icon)
      .setContentTitle(i.getStringExtra("title"))
      .setContentText(t)
      .setStyle(new NotificationCompat.BigTextStyle().bigText(t))
      .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
      .setContentIntent(PendingIntent.getActivity(c, 0, open, f))
      .setAutoCancel(true)
      .build());
  }
}
''')
s=open(main).read()
if 'OlvoDailyPlugin' not in s:
    s,n=re.subn(r'(\n[ \t]*)(super\.onCreate\()',r'\1registerPlugin(OlvoDailyPlugin.class);\1\2',s,count=1)
    assert n==1,'super.onCreate haikupatikana'
    open(main,'w').write(s)
m='android/app/src/main/AndroidManifest.xml'
x=open(m).read()
if 'OlvoDailyReceiver' not in x:
    x=x.replace('</application>','    <receiver android:name=".OlvoDailyReceiver" android:exported="false" />\n    </application>',1)
if 'android.permission.POST_NOTIFICATIONS' not in x:
    x=x.replace('<application','<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n    <application',1)
open(m,'w').write(x)
print('notif-setup: sawa')
PY

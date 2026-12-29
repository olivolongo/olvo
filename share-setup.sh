#!/bin/bash
# OLVO POS: kupokea SMS iliyoshirikiwa (Share)
set -e
python3 - <<'PY'
import glob,io,re
main=glob.glob('android/app/src/main/java/**/MainActivity.java',recursive=True)[0]
open(main.replace('MainActivity','OlvoSharePlugin'),'w').write('''package com.olvo.pos;

import android.content.Intent;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "OlvoShare")
public class OlvoSharePlugin extends Plugin {
  private String text = "";

  private void grab(Intent i) {
    if (i == null || !Intent.ACTION_SEND.equals(i.getAction())) return;
    if ((i.getFlags() & Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return;
    CharSequence c = i.getCharSequenceExtra(Intent.EXTRA_TEXT);
    if (c != null) text = c.toString();
    i.removeExtra(Intent.EXTRA_TEXT);
  }

  @Override
  public void load() { grab(getActivity().getIntent()); }

  @Override
  protected void handleOnNewIntent(Intent i) { super.handleOnNewIntent(i); grab(i); }

  @PluginMethod
  public void take(PluginCall call) {
    JSObject r = new JSObject();
    r.put("text", text);
    text = "";
    call.resolve(r);
  }
}
''')
s=open(main).read()
if 'OlvoSharePlugin' not in s:
    s,n=re.subn(r'(\n[ \t]*)(super\.onCreate\()',r'\1registerPlugin(OlvoSharePlugin.class);\1\2',s,count=1)
    assert n==1,'super.onCreate haikupatikana'
    open(main,'w').write(s)
m='android/app/src/main/AndroidManifest.xml'
x=open(m).read()
if 'android.intent.action.SEND"' not in x:
    f='''    <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
        '''
    i=x.index('MainActivity"'); j=x.index('</activity>',i)
    x=x[:j]+f+x[j:]
    open(m,'w').write(x)
print('share-setup: sawa')
PY

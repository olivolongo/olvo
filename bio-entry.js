import { registerPlugin } from '@capacitor/core';
import { Filesystem, Directory } from '@capacitor/filesystem';
import { Share } from '@capacitor/share';
import { LocalNotifications } from '@capacitor/local-notifications';
import { BiometricAuth } from '@aparajita/capacitor-biometric-auth';

var OlvoSms = registerPlugin('OlvoSms');
var OlvoCam = registerPlugin('OlvoCamera');
window.OlvoCamReq = function () {
  return OlvoCam.request().then(function (r) {
    return !!(r && r.granted);
  });
};
window.OlvoSmsSend = function (to, text) {
  return OlvoSms.send({ to: to, text: text });
};

window.OlvoBio = {
  auth: function (reason) {
    return BiometricAuth.authenticate({
      reason: reason || 'Thibitisha kwa alama ya kidole',
      cancelTitle: 'Ghairi',
      allowDeviceCredential: false,
      androidTitle: 'Olvo POS',
      androidSubtitle: reason || 'Thibitisha kwa alama ya kidole',
      androidConfirmationRequired: false
    });
  }
};

BiometricAuth.checkBiometry()
  .then(function (r) {
    if (r && r.isAvailable) {
      window.OlvoBioOK = true;
      window.dispatchEvent(new Event('olvobio'));
    }
  })
  .catch(function () {});

// System-tray notifications
function olvoChannel() {
  return LocalNotifications.createChannel({
    id: 'olvo',
    name: 'Arifa za Olvo POS',
    importance: 4,
    visibility: 1,
    vibration: true
  }).catch(function () {});
}
window.OlvoNotifyInit = function () {
  return olvoChannel()
    .then(function () { return LocalNotifications.checkPermissions(); })
    .then(function (p) {
      if (p.display === 'granted') return true;
      return LocalNotifications.requestPermissions().then(function (r) {
        return r.display === 'granted';
      });
    });
};
window.OlvoNotify = function (title, body) {
  return olvoChannel().then(function () {
    return LocalNotifications.schedule({
      notifications: [{
        id: Math.floor(Date.now() % 2000000000),
        title: title,
        body: body,
        channelId: 'olvo'
      }]
    });
  });
};

// Native sharing: the in-app browser has no Web Share API, so connect it to Android's share sheet.
function olvoFileToCache(f) {
  return new Promise(function (ok, no) {
    var fr = new FileReader();
    fr.onload = function () {
      var data = String(fr.result).split(',')[1];
      var name = Date.now() + '-' + String(f.name || 'file').replace(/[^\w.\-]+/g, '_');
      Filesystem.writeFile({ path: name, data: data, directory: Directory.Cache })
        .then(function (r) { ok(r.uri); })
        .catch(no);
    };
    fr.onerror = function () { no(fr.error); };
    fr.readAsDataURL(f);
  });
}
navigator.canShare = function (d) {
  return !!d && ((d.files && d.files.length > 0) || !!d.text || !!d.title || !!d.url);
};
navigator.share = function (d) {
  d = d || {};
  var fs = d.files || [];
  return Promise.all(fs.map(olvoFileToCache))
    .then(function (uris) {
      var o = { title: d.title, text: d.text, url: d.url, dialogTitle: d.title || 'Shiriki' };
      if (uris.length) o.files = uris;
      return Share.share(o);
    })
    .catch(function (e) {
      if (/cancel/i.test(String((e && e.message) || e))) return;
      throw e;
    });
};

// Printing: open RawBT directly through Android
var OlvoPrint = registerPlugin('OlvoPrint');
window.OlvoRawBT = function (b64) {
  return OlvoPrint.open({ data: b64 });
};

// window.print() does nothing inside the app: use Android's print dialog (printers or Save as PDF)
window.print = function () {
  OlvoPrint.printPage().catch(function (e) {
    alert(String((e && e.message) || e));
  });
};

// Contacts: read the phone's contact list directly
var OlvoContacts = registerPlugin('OlvoContacts');
window.OlvoContactsList = function () {
  return OlvoContacts.list().then(function (r) {
    var seen = {}, out = [];
    ((r && r.contacts) || []).forEach(function (c) {
      var k = (c.n || '').toLowerCase() + '|' + String(c.p || '').replace(/\D/g, '');
      if ((c.n || c.p) && !seen[k]) { seen[k] = 1; out.push({ n: c.n, p: c.p }); }
    });
    return out;
  });
};

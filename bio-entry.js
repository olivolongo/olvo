import { registerPlugin } from '@capacitor/core';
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

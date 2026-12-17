import { registerPlugin } from '@capacitor/core';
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

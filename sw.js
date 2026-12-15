var C='olvo-v2';
self.addEventListener('install',function(e){e.waitUntil(caches.open(C).then(function(c){return c.addAll(['./','manifest.webmanifest','icon-192.png','icon-512.png'])}).then(function(){return self.skipWaiting()}))});
self.addEventListener('activate',function(e){e.waitUntil(self.clients.claim())});
// Mtandao kwanza (ili masasisho yafike), akiba ikiwa hakuna mtandao
self.addEventListener('fetch',function(e){var r=e.request,u=new URL(r.url);if(r.method!=='GET')return;
  if(u.hostname==='cdn.jsdelivr.net'){e.respondWith(caches.open(C).then(function(c){return c.match(r).then(function(m){return m||fetch(r).then(function(res){c.put(r,res.clone());return res})})}));return}
  if(u.origin!==location.origin)return;
  var page=r.mode==='navigate',key=page?'./':r;
  e.respondWith(fetch(r).then(function(res){if(res.ok&&(page||!u.search)){var c=res.clone();caches.open(C).then(function(x){x.put(key,c)})}return res}).catch(function(){return caches.match(key).then(function(m){return m||Response.error()})}))});

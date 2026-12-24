var CACHE = 'procraft-web-v3';
var FILES = [
  './', 'index.html', 'css/app.css', 'manifest.webmanifest',
  'js/icons.js', 'js/brushes.js', 'js/engine.js', 'js/ui.js',
  'img/icon-192.png', 'img/icon-512.png', 'img/icon-maskable-512.png',
  'img/apple-touch-icon.png', 'img/apple-touch-icon-152.png', 'img/apple-touch-icon-167.png',
  'tips/grain.png', 'tips/rough.png', 'tips/charcoal.png', 'tips/spray.png',
  'tips/water.png', 'tips/canvas.png', 'tips/blotch.png', 'tips/ink.png',
  'tips/flat.png', 'tips/pastel.png', 'tips/paper.png', 'tips/spray2.png'
];
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return c.addAll(FILES); }).then(function () { return self.skipWaiting(); }));
});
self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.map(function (k) { if (k !== CACHE) return caches.delete(k); }));
  }).then(function () { return self.clients.claim(); }));
});
self.addEventListener('fetch', function (e) {
  var req = e.request;
  if (req.method !== 'GET') return;
  // Pages: network first so updates show up, cache fallback when offline
  if (req.mode === 'navigate') {
    e.respondWith(fetch(req).then(function (res) {
      if (res && res.status === 200 && res.type === 'basic') {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(req, copy); });
      }
      return res;
    }).catch(function () {
      return caches.match(req).then(function (hit) { return hit || caches.match('index.html'); });
    }));
    return;
  }
  // Assets: cache first, fill the cache when online
  e.respondWith(caches.match(req).then(function (hit) {
    if (hit) return hit;
    return fetch(req).then(function (res) {
      if (res && res.status === 200 && res.type === 'basic') {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(req, copy); });
      }
      return res;
    });
  }));
});

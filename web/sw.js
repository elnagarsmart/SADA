// SADA service worker: keeps the app shell available offline, and makes sure a
// published build reaches people instead of an old cached one.
//
// The cache name carries the version, so a new build starts from an empty
// cache and the old one is deleted on activate. The files that decide which
// build runs (the HTML, the bootstrap and main.dart.js) are network-first:
// the network answers when it can, and the cache is only the offline fallback.
const VERSION = '1.0.23';
const CACHE = 'sada-shell-' + VERSION;
const CORE = [
  './',
  'index.html',
  'manifest.json',
  'flutter_bootstrap.js',
  'main.dart.js',
  'favicon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
];

// Always ask the network first for these; a stale copy here is exactly how a
// browser ends up running last week's build.
const NETWORK_FIRST = [
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'version.json',
  'release.json',
  'versions.json',
];

function keyOf(request) {
  const url = new URL(request.url);
  return url.origin + url.pathname;
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE)
      .then((cache) => Promise.allSettled(
        CORE.map((item) => cache.add(new Request(item, { cache: 'reload' })))
      ))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(
        keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))
      ))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('message', (event) => {
  const data = event.data;
  if (data === 'SKIP_WAITING' || (data && data.type === 'SKIP_WAITING')) {
    self.skipWaiting();
  }
});

function networkFirst(request) {
  return fetch(request)
    .then((response) => {
      if (response && response.status === 200 && response.type === 'basic') {
        const copy = response.clone();
        caches.open(CACHE).then((cache) => cache.put(keyOf(request), copy)).catch(() => {});
      }
      return response;
    })
    .catch(() => caches.match(request).then((cached) => cached || caches.match('index.html')));
}

function cacheFirst(request) {
  return caches.match(request).then((cached) => {
    if (cached) return cached;
    return fetch(request).then((response) => {
      if (response && response.status === 200 && response.type === 'basic') {
        const copy = response.clone();
        caches.open(CACHE).then((cache) => cache.put(keyOf(request), copy)).catch(() => {});
      }
      return response;
    });
  });
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  // A page load is always network-first: it is what decides the build.
  if (request.mode === 'navigate') {
    event.respondWith(networkFirst(request));
    return;
  }

  const name = url.pathname.split('/').pop() || '';
  if (NETWORK_FIRST.indexOf(name) >= 0) {
    event.respondWith(networkFirst(request));
    return;
  }

  event.respondWith(cacheFirst(request));
});

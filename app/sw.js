/* StormRaven OS Mobile — offline shell service worker */
const CACHE = 'stormraven-mobile-v3';
const SHELL = [
  './',
  './index.html',
  './style.css',
  './app.js',
  './manifest.json',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/apple-touch-icon.png'
];
const API_SUFFIXES = ['/status','/health','/state','/tabs','/decisions','/commands','/command','/signals','/events','/ws','/install-mobile.sh'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim())
  );
});

function cacheable(req, res) {
  return req.method === 'GET' && res && res.ok && new URL(req.url).origin === self.location.origin;
}

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  // never cache API/WS/installer traffic to the kernel gateway (any subpath)
  if (API_SUFFIXES.some((s) => url.pathname === s || url.pathname.endsWith(s))) return;
  if (e.request.method !== 'GET') return;

  // Network-first for the shell so updates reach installed PWAs;
  // fall back to cache only when offline.
  e.respondWith(
    fetch(e.request).then((r) => {
      if (cacheable(e.request, r)) {
        const copy = r.clone();
        caches.open(CACHE).then((c) => c.put(e.request, copy));
      }
      return r;
    }).catch(() => caches.match(e.request).then((m) => m || (e.request.mode === 'navigate' ? caches.match('./index.html') : Response.error())))
  );
});

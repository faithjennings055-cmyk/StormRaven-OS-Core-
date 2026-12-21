/* StormRaven OS 4.0.4 Ymir HUD — offline shell only. API traffic is never cached,
   so a cached shell can never show stale telemetry as live. */
const CACHE = 'stormraven-ymir-hud-v4';
const SHELL = ['./','./index.html','./style.css','./app.js','./manifest.json','./icons/icon-192.png','./icons/icon-512.png'];
const API = ['/health','/status','/state','/command','/commands','/tabs','/decisions','/signals'];
self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || API.some(s => u.pathname === s || u.pathname.endsWith(s))) return;
  e.respondWith(fetch(e.request).then(r => {
    if (r && r.ok && u.origin === self.location.origin) { const c = r.clone(); caches.open(CACHE).then(x => x.put(e.request, c)); }
    return r;
  }).catch(() => caches.match(e.request).then(m => m || (e.request.mode === 'navigate' ? caches.match('./index.html') : Response.error()))));
});

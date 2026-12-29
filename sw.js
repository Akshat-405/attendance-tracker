const SCOPE = self.registration.scope;
const CACHE_PREFIX = 'attendance-tracker:' + SCOPE;
const CACHE = CACHE_PREFIX + ':v6';
const SUPABASE_SCRIPT = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2';
const APP = ['./', './index.html', './manifest.json', './icon.svg'];

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    await cache.addAll(APP.map(path => new Request(new URL(path, SCOPE), {cache:'reload'})));
    // The app can still install if the CDN is temporarily unavailable.
    try {
      const response = await fetch(SUPABASE_SCRIPT, {mode:'no-cors'});
      if (response.ok || response.type === 'opaque') await cache.put(SUPABASE_SCRIPT, response);
    } catch {}
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(key => key.startsWith(CACHE_PREFIX + ':') && key !== CACHE)
      .map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});

async function cacheResponse(cache, request, response) {
  if (response.ok || response.type === 'opaque') {
    await cache.put(request, response.clone()).catch(() => {});
  }
  return response;
}

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;
  if (request.url === SUPABASE_SCRIPT && request.mode === 'no-cors') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      return (await cache.match(request)) || cacheResponse(cache, request, await fetch(request));
    })());
    return;
  }
  if (!request.url.startsWith(SCOPE)) return;
  const path = new URL(request.url).pathname;
  const navigation = request.mode === 'navigate' || path.endsWith('/index.html');
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    if (!navigation) {
      const cached = await cache.match(request);
      if (cached) return cached;
    }
    try {
      const response = await fetch(request);
      if (navigation && !response.ok) {
        const cached = await cache.match(new URL('index.html', SCOPE));
        return cached || response;
      }
      return cacheResponse(cache, request, response);
    } catch {
      if (navigation) {
        const cached = await cache.match(new URL('index.html', SCOPE));
        if (cached) return cached;
      }
      return Response.error();
    }
  })());
});

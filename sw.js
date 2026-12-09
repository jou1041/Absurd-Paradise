// 荒謬樂園 service worker：只負責推播通知，不快取任何東西（每次打開都是最新版）。
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { body: e.data && e.data.text() }; }
  const title = d.title || '荒謬樂園';
  e.waitUntil(self.registration.showNotification(title, {
    body: d.body || '樂園裡有事情發生了。',
    icon: 'icon-192.png',
    badge: 'icon-192.png',
    tag: d.tag || 'ap',
    data: { url: d.url || './' }
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL(e.notification.data && e.notification.data.url || './', self.registration.scope).href;
  e.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) { if (c.url.startsWith(self.registration.scope)) { await c.focus(); c.postMessage({ type: 'push-open', url }); return; } }
    await self.clients.openWindow(url);
  })());
});

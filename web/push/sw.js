/* Service worker só das notificações push do BaseTec OS.
   Fica em /push/ para não atrapalhar o service worker do Flutter. */

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  var dados = {};

  try {
    dados = event.data ? event.data.json() : {};
  } catch (e) {
    dados = { titulo: 'BaseTec OS', corpo: event.data ? event.data.text() : '' };
  }

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(function (janelas) {
        // Com o app aberto e visível, o próprio app já avisa (som + caixa).
        var visivel = janelas.some(function (j) {
          return j.visibilityState === 'visible' && j.focused;
        });
        if (visivel) return;

        return self.registration.showNotification(dados.titulo || 'BaseTec OS', {
          body: dados.corpo || '',
          icon: '/icons/Icon-192.png',
          badge: '/icons/Icon-192.png',
          tag: dados.tag || 'basetec-os',
          renotify: true,
          requireInteraction: true,
          vibrate: [300, 150, 300, 150, 600],
          data: { url: dados.url || '/' }
        });
      })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();

  var destino = (event.notification.data && event.notification.data.url) || '/';

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(function (janelas) {
        for (var i = 0; i < janelas.length; i++) {
          if ('focus' in janelas[i]) return janelas[i].focus();
        }
        if (self.clients.openWindow) return self.clients.openWindow(destino);
      })
  );
});

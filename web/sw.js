// Guarda la app para que abra rápido; siempre intenta la versión más nueva primero.
const CACHE = 'pedidos-v75';
const BASE = ['./', 'index.html', 'config.js', 'css/aspecto.css', 'vendor/fuentes/inter-latin-400-normal.woff2', 'vendor/fuentes/inter-latin-500-normal.woff2', 'vendor/fuentes/inter-latin-600-normal.woff2', 'vendor/fuentes/inter-latin-700-normal.woff2', 'vendor/fuentes/space-grotesk-latin-600-normal.woff2', 'js/marco.js', 'js/acciones.js', 'js/arranque.js', 'js/modulos.js', 'js/inventarios.js', 'js/mermas.js', 'js/nucleo.js', 'js/pedidos.js', 'js/faltantes.js', 'js/almacen.js', 'js/caducidades.js', 'js/ajustes.js', 'js/escaner.js', 'js/resumen.js', 'js/enlaces.js', 'js/altas.js', 'js/traspasos.js', 'js/bitacora.js', 'js/catalogo.js', 'js/dospasos.js', 'vendor/supabase.js', 'vendor/xlsx.full.min.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png', 'icon-48.png', 'icon-apple-180.png', 'icon-maskable-512.png', 'logos/beercode.png', 'logos/natoo.png', 'logos/reserva.png'];

self.addEventListener('install', e => {
  // cache:'reload' → baja los archivos del servidor, nunca de la caché del navegador
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(BASE.map(u => new Request(u, { cache: 'reload' })))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return; // Supabase nunca se cachea
  e.respondWith(
    // cache:'no-cache' → pregunta siempre al servidor si hay versión nueva (si no la hay, responde rápido sin bajarla),
    // para no quedarse con una versión antigua guardada por el navegador hasta 10 minutos.
    fetch(e.request, { cache: 'no-cache' })
      .then(r => { if (r.ok) { const copia = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copia)); } return r; })
      .catch(() => caches.match(e.request))
  );
});

// Notificaciones push (llegan aunque la app esté cerrada)
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { cuerpo: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.titulo || 'Pedidos', {
    body: d.cuerpo || '', tag: d.tag || undefined, renotify: !!d.tag,
    icon: 'icon-192.png', badge: 'icon-192.png', vibrate: [120, 60, 120]
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(cs => {
    const c = cs.find(x => x.url.startsWith(self.registration.scope));
    return c ? c.focus() : self.clients.openWindow('./');
  }));
});

// videoaulas.online: service worker minimo, so para o Android/Chrome oferecer "Instalar app".
// Nao guarda nada em cache: tudo vem sempre da rede (as versoes novas aparecem na hora).
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  if (e.request.mode === 'navigate') e.respondWith(fetch(e.request));
});

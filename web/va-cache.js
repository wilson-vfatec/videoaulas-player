// videoaulas.online: baixa em segundo plano a aula que esta sendo assistida e guarda no aparelho
// (o service worker sw-instalar.js pede; ele mesmo serve a copia guardada nas proximas vezes e apaga as antigas).
(function () {
  if (!('serviceWorker' in navigator) || !window.caches) return;
  var CACHE = 'va-aulas-v1';
  var baixando = {};
  try { if (navigator.storage && navigator.storage.persist) navigator.storage.persist(); } catch (_) {}
  // registra o service worker (flutter_service_worker.js = sw-instalar.js). O Flutter novo nao registra mais e os
  // aparelhos ficavam com o service worker antigo (sem cache); updateViaCache 'none' + update() pega sempre o atual.
  navigator.serviceWorker.register('/flutter_service_worker.js?va=4', { updateViaCache: 'none' })
    .then(function (r) { r.update(); }).catch(function () {});

  function podeBaixar() {
    var c = navigator.connection;
    if (!c) return true;
    if (c.saveData) return false;            // economia de dados ligada
    return c.type !== 'cellular';            // so no Wi-Fi/cabo (nao gasta o plano do celular)
  }

  navigator.serviceWorker.addEventListener('message', function (ev) {
    var d = ev.data || {};
    if (!d.vaBaixar || baixando[d.chave] || !podeBaixar()) return;
    baixando[d.chave] = true;
    // espera 20 s (a aula enche o buffer primeiro) e baixa devagar, no maximo ~4 Mbit/s, para nao disputar a
    // internet com a propria aula (o video vem do NAS de casa pela internet; baixar a toda travava a aula)
    new Promise(function (ok) { setTimeout(ok, 20000); })
      .then(function () { return fetch(d.vaBaixar, { headers: { 'X-Va-Baixar': '1' } }); })
      .then(function (r) {
        if (!r.ok || r.status !== 200 || !r.body) throw new Error('http ' + r.status);
        var LIMITE = 500 * 1024, t0 = Date.now(), lidos = 0; // bytes por segundo
        var freio = new TransformStream({
          transform: function (pedaco, ctl) {
            ctl.enqueue(pedaco);
            lidos += pedaco.byteLength;
            var espera = (lidos / LIMITE) * 1000 - (Date.now() - t0);
            return espera > 0 ? new Promise(function (ok) { setTimeout(ok, espera); }) : undefined;
          },
        });
        var h = new Headers({ 'Content-Type': r.headers.get('Content-Type') || 'video/mp4' });
        if (r.headers.get('Content-Length')) h.set('Content-Length', r.headers.get('Content-Length'));
        return caches.open(CACHE).then(function (c) { return c.put(d.chave, new Response(r.body.pipeThrough(freio), { headers: h })); });
      })
      .then(function () {
        var sw = navigator.serviceWorker.controller;
        if (sw) sw.postMessage({ vaRegistrar: { chave: d.chave, tag: d.tag } });
      })
      .catch(function () {})
      .then(function () { delete baixando[d.chave]; });
  });
})();

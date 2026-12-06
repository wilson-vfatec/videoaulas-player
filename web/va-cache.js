// videoaulas.online: baixa em segundo plano a aula que esta sendo assistida e guarda no aparelho
// (o service worker sw-instalar.js pede; ele mesmo serve a copia guardada nas proximas vezes e apaga as antigas).
(function () {
  if (!('serviceWorker' in navigator) || !window.caches) return;
  var CACHE = 'va-aulas-v1';
  var baixando = {};
  try { if (navigator.storage && navigator.storage.persist) navigator.storage.persist(); } catch (_) {}
  // registra o service worker (flutter_service_worker.js = sw-instalar.js). O Flutter novo nao registra mais e os
  // aparelhos ficavam com o service worker antigo (sem cache); updateViaCache 'none' + update() pega sempre o atual.
  navigator.serviceWorker.register('/flutter_service_worker.js?va=3', { updateViaCache: 'none' })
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
    fetch(d.vaBaixar, { headers: { 'X-Va-Baixar': '1' } })
      .then(function (r) {
        if (!r.ok || r.status !== 200) throw new Error('http ' + r.status);
        return caches.open(CACHE).then(function (c) { return c.put(d.chave, r); });
      })
      .then(function () {
        var sw = navigator.serviceWorker.controller;
        if (sw) sw.postMessage({ vaRegistrar: { chave: d.chave, tag: d.tag } });
      })
      .catch(function () {})
      .then(function () { delete baixando[d.chave]; });
  });
})();

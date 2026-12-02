// videoaulas.online: percebe quando saiu uma versao nova do site e recarrega a pagina sozinho,
// so quando e seguro (sem video tocando, sem PDF aberto e sem campo sendo digitado).
// A versao e o hash que o videoaulas-publicar.sh poe em "flutter_bootstrap.js?v=<hash>" no index.html.
(function () {
  var re = /flutter_bootstrap\.js\?v=([0-9a-f]+)/;
  var tag = document.querySelector('script[src*="flutter_bootstrap.js"]');
  var m = tag && re.exec(tag.getAttribute('src'));
  if (!m) return; // rodando sem o script de publicacao (ex.: flutter run)
  var atual = m[1], nova = null;

  function videos(raiz) {
    var lista = Array.prototype.slice.call(raiz.querySelectorAll('video'));
    raiz.querySelectorAll('*').forEach(function (el) {
      if (el.shadowRoot) lista = lista.concat(videos(el.shadowRoot));
    });
    return lista;
  }

  function seguro() {
    if (document.querySelector('iframe[src*="/pdf/"]')) return false; // leitor de PDF aberto
    var ativo = document.activeElement;
    if (ativo && /^(INPUT|TEXTAREA)$/.test(ativo.tagName) && ativo.value) return false; // digitando
    // player aberto (mesmo pausado): espera fechar para nao perder a tela da aula
    return videos(document).every(function (v) { return !v.src && !v.currentSrc; });
  }

  function tentar() {
    if (nova && seguro()) location.reload();
  }

  function conferir() {
    if (nova) return tentar();
    fetch('index.html?nc=' + Date.now(), { cache: 'no-store' })
      .then(function (r) { return r.ok ? r.text() : ''; })
      .then(function (html) {
        var v = re.exec(html);
        if (v && v[1] !== atual) { nova = v[1]; tentar(); }
      })
      .catch(function () {});
  }

  setInterval(conferir, 2 * 60 * 1000);   // de 2 em 2 minutos
  setInterval(tentar, 15 * 1000);         // versao nova achada: recarrega assim que ficar seguro
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'visible') conferir(); // voltou para a aba
  });
  window.addEventListener('focus', conferir);
})();

// videoaulas.online: transmitir a aula para a TV (Chromecast) pelo Google Cast do Chrome.
// O Dart chama window.vaCast.transmitir(url, titulo, subtitulo, capa, segundos) e window.vaCast.parar().
(function () {
  var pronto = false;
  window.__onGCastApiAvailable = function (ok) {
    if (!ok || !window.cast || !cast.framework) return;
    cast.framework.CastContext.getInstance().setOptions({
      receiverApplicationId: chrome.cast.media.DEFAULT_MEDIA_RECEIVER_APP_ID,
      autoJoinPolicy: chrome.cast.AutoJoinPolicy.ORIGIN_SCOPED,
    });
    pronto = true;
  };

  function sessao() {
    return pronto ? cast.framework.CastContext.getInstance().getCurrentSession() : null;
  }

  // <video> da aula (pode estar dentro de shadow root do Flutter)
  function video(raiz) {
    raiz = raiz || document;
    var v = raiz.querySelector('video');
    if (v) return v;
    var todos = raiz.querySelectorAll('*');
    for (var i = 0; i < todos.length; i++) {
      if (todos[i].shadowRoot) { v = video(todos[i].shadowRoot); if (v) return v; }
    }
    return null;
  }

  // Android: Remote Playback API (o proprio <video> vai para o Chromecast; o celular continua controlando)
  function remoto() {
    var v = video();
    return v && v.remote ? v : null;
  }

  window.vaCast = {
    // o SDK do Cast so existe no Chrome (computador e Android)
    disponivel: function () { return pronto || !!remoto(); },
    transmitindo: function () { var v = remoto(); return !!sessao() || !!(v && v.remote.state !== 'disconnected'); },
    // devolve '' se deu certo, ou a mensagem do erro
    transmitir: function (url, titulo, subtitulo, capa, segundos) {
      var v = remoto();
      if (v && (!pronto || /Android/i.test(navigator.userAgent))) {
        v.disableRemotePlayback = false;
        return v.remote.prompt().then(function () { return 'remoto'; }).catch(function (e) {
          if (e && e.name === 'NotAllowedError') return 'cancelado';
          if (e && e.name === 'NotFoundError') return 'Nenhuma TV com Chromecast encontrada nesta rede Wi-Fi.';
          if (e && e.name === 'NotSupportedError') {
            // video por MSE/HLS nao vai pela Remote Playback: tenta o SDK do Cast
            return pronto ? window.vaCast.sdk(url, titulo, subtitulo, capa, segundos)
                          : 'Este vídeo não pode ser transmitido por este navegador.';
          }
          return 'Não foi possível transmitir: ' + (e && (e.message || e.name) || e);
        });
      }
      return window.vaCast.sdk(url, titulo, subtitulo, capa, segundos);
    },
    sdk: function (url, titulo, subtitulo, capa, segundos) {
      if (!pronto) return Promise.resolve('A transmissão só funciona no Google Chrome (computador ou Android).');
      var ctx = cast.framework.CastContext.getInstance();
      var abrir = ctx.getCurrentSession() ? Promise.resolve() : ctx.requestSession();
      return abrir.then(function () {
        var tipo = url.indexOf('.m3u8') >= 0 ? 'application/x-mpegURL' : 'video/mp4';
        var info = new chrome.cast.media.MediaInfo(url, tipo);
        info.streamType = chrome.cast.media.StreamType.BUFFERED;
        var meta = new chrome.cast.media.GenericMediaMetadata();
        meta.title = titulo || '';
        meta.subtitle = subtitulo || '';
        if (capa) meta.images = [new chrome.cast.Image(capa)];
        info.metadata = meta;
        var pedido = new chrome.cast.media.LoadRequest(info);
        pedido.currentTime = segundos || 0;
        pedido.autoplay = true;
        return ctx.getCurrentSession().loadMedia(pedido).then(function () { return ''; });
      }).catch(function (e) {
        if (e === 'cancel' || (e && e.code === 'cancel')) return 'cancelado';
        return 'Não foi possível transmitir: ' + (e && (e.description || e.code) || e);
      });
    },
    // encerra a transmissao e devolve a posicao (segundos) em que a TV estava, ou -1
    parar: function () {
      var v = remoto();
      if (v && v.remote.state !== 'disconnected') { v.remote.prompt().catch(function () {}); return -2; }
      var s = sessao();
      if (!s) return -1;
      var m = s.getMediaSession();
      var pos = m ? m.getEstimatedTime() : -1;
      cast.framework.CastContext.getInstance().endCurrentSession(true);
      return pos;
    },
  };
})();

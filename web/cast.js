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

  window.vaCast = {
    // o SDK do Cast so existe no Chrome (computador e Android)
    disponivel: function () { return pronto; },
    transmitindo: function () { return !!sessao(); },
    // devolve '' se deu certo, ou a mensagem do erro
    transmitir: function (url, titulo, subtitulo, capa, segundos) {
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
      var s = sessao();
      if (!s) return -1;
      var m = s.getMediaSession();
      var pos = m ? m.getEstimatedTime() : -1;
      cast.framework.CastContext.getInstance().endCurrentSession(true);
      return pos;
    },
  };
})();

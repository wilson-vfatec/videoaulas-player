// videoaulas.online: ajustes do leitor de PDF (PDF.js, o mesmo do Firefox).
// - tema escuro sempre (as cores grafite/ambar ficam em videoaulas.css);
// - zoom inicial: 80% da largura da tela (a largura inteira ficava grande demais);
// - o PDF.js ja guarda neste navegador a pagina e o zoom de cada PDF e reabre onde parou.
document.addEventListener('webviewerloaded', () => {
  const o = window.PDFViewerApplicationOptions;
  if (!o) return;
  o.set('viewerCssTheme', 2); // 2 = escuro
  o.set('defaultZoomValue', 'page-width');
  o.set('sidebarViewOnLoad', 0); // miniaturas fechadas ao abrir
});

window.addEventListener('load', async () => {
  const app = window.PDFViewerApplication;
  if (!app) return;
  await app.initializedPromise;
  let feito = false;
  app.eventBus.on('pagesinit', () => {
    // deixa o PDF.js aplicar a posicao guardada; se ficou na largura da tela, reduz para 80%
    setTimeout(() => {
      const v = app.pdfViewer;
      if (feito || !v) return;
      feito = true;
      if (v.currentScaleValue === 'page-width') v.currentScale = v.currentScale * 0.8;
    }, 0);
  });
  // avisa o portal (janela de fora) a pagina atual: guarda onde parou e a capa do "Continuar lendo"
  let espera = null;
  const avisar = () => {
    const pagina = app.page, paginas = app.pagesCount;
    if (window.parent !== window && pagina) {
      window.parent.postMessage({ tipo: 'va-pagina', pagina, paginas }, location.origin);
    }
  };
  app.eventBus.on('pagechanging', () => {
    clearTimeout(espera);
    espera = setTimeout(avisar, 1500);
  });
  window.addEventListener('pagehide', avisar);
});

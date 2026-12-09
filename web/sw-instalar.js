// videoaulas.online: service worker.
// 1) permite o "Instalar app" no Android/Chrome (navegacao sempre da rede: versoes novas aparecem na hora);
// 2) guarda no aparelho as 5 ultimas aulas e os 5 ultimos PDFs abertos (pedido do usuario em 06/12/2026).
//    Aula: chave = id do video, versao = Tag (ETag do arquivo no Jellyfin, muda quando o arquivo e trocado).
//    PDF: chave = caminho do arquivo, versao = tamanho + data (conferidos em segundo plano a cada abertura).
//    Ao passar de 5, apaga o mais antigo. O download da aula e feito pela pagina (va-cache.js), que fica aberta
//    durante a aula; o do PDF (pequeno) e feito aqui.
const CACHE = 'va-aulas-v1';
const META = '/va-meta.json';
const LIMITE = 5;

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil((async () => {
  await self.clients.claim();
  // apaga as aulas guardadas antes (o cache de videos foi desligado); os PDFs continuam
  try {
    const c = await caches.open(CACHE);
    for (const k of await c.keys()) if (new URL(k.url).pathname.startsWith('/va/v/')) await c.delete(k);
    const m = await lerMeta(c); m.v = []; await gravarMeta(c, m);
  } catch (_) {}
})()));

async function lerMeta(c) {
  const r = await c.match(META);
  try { return r ? await r.json() : { v: [], p: [] }; } catch (_) { return { v: [], p: [] }; }
}
async function gravarMeta(c, m) {
  await c.put(META, new Response(JSON.stringify(m), { headers: { 'Content-Type': 'application/json' } }));
}
// poe/atualiza a entrada no topo e apaga o que passar do limite
async function registrar(lista, chave, dados) {
  const c = await caches.open(CACHE);
  const m = await lerMeta(c);
  m[lista] = (m[lista] || []).filter((x) => x.k !== chave);
  m[lista].unshift(Object.assign({ k: chave, t: Date.now() }, dados));
  for (const velho of m[lista].splice(LIMITE)) await c.delete(velho.k);
  await gravarMeta(c, m);
}
const tocados = {};
async function tocar(lista, chave) {        // "assistido agora": sobe para o topo (no maximo 1x por minuto)
  if (tocados[chave] && Date.now() - tocados[chave] < 60000) return;
  tocados[chave] = Date.now();
  const c = await caches.open(CACHE);
  const m = await lerMeta(c);
  const i = (m[lista] || []).findIndex((x) => x.k === chave);
  if (i < 0) return;
  const [e] = m[lista].splice(i, 1);
  e.t = Date.now();
  m[lista].unshift(e);
  await gravarMeta(c, m);
}
async function apagar(lista, chave) {
  const c = await caches.open(CACHE);
  const m = await lerMeta(c);
  m[lista] = (m[lista] || []).filter((x) => x.k !== chave);
  await c.delete(chave);
  await gravarMeta(c, m);
}

// responde do cache respeitando o pedido de intervalo (o <video> pede pedacos com Range)
async function servir(resp, req) {
  const range = req.headers.get('Range');
  const tipo = resp.headers.get('Content-Type') || 'application/octet-stream';
  if (!range) return resp;
  const blob = await resp.blob();
  const m = /bytes=(\d*)-(\d*)/.exec(range);
  const total = blob.size;
  let ini = m && m[1] !== '' ? parseInt(m[1], 10) : 0;
  let fim = m && m[2] !== '' ? parseInt(m[2], 10) : total - 1;
  if (m && m[1] === '' && m[2] !== '') { ini = Math.max(0, total - parseInt(m[2], 10)); fim = total - 1; }
  fim = Math.min(fim, total - 1);
  if (ini >= total) return new Response(null, { status: 416, headers: { 'Content-Range': 'bytes */' + total } });
  return new Response(blob.slice(ini, fim + 1), {
    status: 206,
    headers: { 'Content-Type': tipo, 'Content-Range': `bytes ${ini}-${fim}/${total}`, 'Content-Length': String(fim - ini + 1), 'Accept-Ranges': 'bytes' },
  });
}

async function avisarPagina(msg) {
  const cs = await self.clients.matchAll({ type: 'window' });
  const c = cs.find((x) => x.url.indexOf('/pdf/') < 0) || cs[0];
  if (c) c.postMessage(msg);
}

async function video(e, url, id) {
  const tag = url.searchParams.get('Tag') || url.searchParams.get('tag') || '';
  const chave = '/va/v/' + id;
  const c = await caches.open(CACHE);
  const m = await lerMeta(c);
  const ent = (m.v || []).find((x) => x.k === chave);
  if (ent && ent.tag === tag) {
    const r = await c.match(chave);
    if (r) { e.waitUntil(tocar('v', chave)); return servir(r, e.request); }
  }
  if (ent) await apagar('v', chave);       // o arquivo mudou no servidor (ou o cache sumiu): baixa de novo
  e.waitUntil(avisarPagina({ vaBaixar: url.href, chave, tag }));
  return fetch(e.request);
}

const conferidos = {};
async function pdf(e, url) {
  const caminho = decodeURIComponent(url.pathname.split('/').slice(4).join('/'));
  const chave = '/va/p/' + caminho;
  const c = await caches.open(CACHE);
  const r = await c.match(chave);
  if (r) {
    e.waitUntil(tocar('p', chave).then(() => conferirPdf(url, chave)));
    return servir(r, e.request);
  }
  const resp = await fetch(url.href);              // arquivo inteiro (mesmo se o leitor pediu um pedaco)
  if (!resp.ok) return fetch(e.request);
  const copia = resp.clone();
  e.waitUntil((async () => {
    await c.put(chave, copia);
    await registrar('p', chave, { tam: resp.headers.get('Content-Length'), data: resp.headers.get('Last-Modified') });
  })());
  return servir(resp, e.request);
}
// PDF guardado: confere em segundo plano se mudou no servidor (tamanho/data); se mudou, apaga (baixa na proxima)
async function conferirPdf(url, chave) {
  if (conferidos[chave] && Date.now() - conferidos[chave] < 600000) return;
  conferidos[chave] = Date.now();
  try {
    const r = await fetch(url.href, { headers: { Range: 'bytes=0-0' } });
    if (!r.ok) return;
    const tam = ((r.headers.get('Content-Range') || '').split('/')[1]) || r.headers.get('Content-Length');
    const data = r.headers.get('Last-Modified');
    const c = await caches.open(CACHE);
    const ent = ((await lerMeta(c)).p || []).find((x) => x.k === chave);
    if (ent && ((tam && ent.tam && tam !== ent.tam) || (data && ent.data && data !== ent.data))) await apagar('p', chave);
  } catch (_) {}
}

self.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.vaRegistrar) e.waitUntil(registrar('v', d.vaRegistrar.chave, { tag: d.vaRegistrar.tag }));
});

self.addEventListener('fetch', (e) => {
  if (e.request.mode === 'navigate') { e.respondWith(fetch(e.request)); return; }
  if (e.request.method !== 'GET') return;
  const url = new URL(e.request.url);
  if (url.origin !== self.location.origin) return;
  if (e.request.headers.get('X-Va-Baixar')) return;   // download feito pela propria pagina: direto da rede
  // videos: cache desligado a pedido do usuario em 08/12/2026 (o download em segundo plano disputava a internet
  // com a propria aula). O navegador busca o video direto do servidor.
  if (/^\/mat\/f\/\d+\/[^/]+\/.+\.pdf$/i.test(url.pathname)) {
    e.respondWith(pdf(e, url).catch(() => fetch(e.request)));
  }
});

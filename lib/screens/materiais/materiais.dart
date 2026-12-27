import 'package:collection/collection.dart';
// videoaulas.online: MATERIAIS (PDF, PPT, planilhas, Word, ZIP) guardados nas pastas do NAS.
// Servidos pelo servico /mat/ da VPS (videoaulas-materiais.py), so para quem esta logado.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart' as ul;
import 'package:web/web.dart' as web;
import 'dart:ui_web' as ui_web;

import 'package:auto_route/auto_route.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/util/nome_aula.dart';
import 'package:fladder/screens/dashboard/top10_row.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';

import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/widgets/shared/item_actions.dart';
import 'package:fladder/widgets/shared/texto_com_dica.dart';

class Material_ {
  final String nome, arquivo, tipo, url;
  final String? miniatura;
  final int tamanho;

  /// mostrado numa colecao/grupo diferente da pasta onde esta no NAS ("Reclassificar")
  final bool reclassificado;

  /// onde o usuario parou no leitor (0 = ainda nao leu); so vem no "Continuar lendo"
  final int pagina, paginas;
  Material_.fromJson(Map<String, dynamic> j)
      : nome = j['nome'] ?? '',
        arquivo = j['arquivo'] ?? '',
        tipo = (j['tipo'] ?? '').toString().toLowerCase(),
        url = j['url'] ?? '',
        miniatura = j['miniatura'],
        tamanho = (j['tamanho'] ?? 0) as int,
        reclassificado = j['reclassificado'] == true,
        pagina = (j['pagina'] ?? 0) as int,
        paginas = (j['paginas'] ?? 0) as int;

  /// 0..1 do quanto ja foi lido (null = sem registro)
  double? get progresso => paginas > 0 && pagina > 0 ? (pagina / paginas).clamp(0.0, 1.0).toDouble() : null;

  /// caminho do arquivo no NAS (o link assinado muda a cada 6 h; o caminho nao)
  String get rel => url.split('/').skip(5).join('/');

  String get tamanhoTxt {
    if (tamanho > 1024 * 1024) return '${(tamanho / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(tamanho / 1024).ceil()} KB';
  }
}

Future<Map<String, List<Material_>>> _buscar(Ref ref, String caminho) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.get(Uri.base.resolve(caminho), headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) return {};
  final g = (jsonDecode(utf8.decode(r.bodyBytes))['grupos'] as Map<String, dynamic>? ?? {});
  return g.map((k, v) => MapEntry(k, (v as List).map((e) => Material_.fromJson(e)).toList()));
}

/// PDFs lidos por ultimo ("Continuar lendo") e favoritos do usuario logado (guardados na VPS).
class MeusMateriais {
  final List<Material_> lidos, favoritos;
  const MeusMateriais(this.lidos, this.favoritos);
  static const vazio = MeusMateriais([], []);
  bool favorito(Material_ m) => favoritos.any((f) => f.rel == m.rel);
  factory MeusMateriais.fromJson(Map<String, dynamic> j) => MeusMateriais(
        ((j['lidos'] as List?) ?? []).map((e) => Material_.fromJson(e)).toList(),
        ((j['favoritos'] as List?) ?? []).map((e) => Material_.fromJson(e)).toList(),
      );
}

final meusMateriaisProvider = FutureProvider<MeusMateriais>((ref) async {
  final token = ref.watch(userProvider)?.credentials.token ?? '';
  if (token.isEmpty) return MeusMateriais.vazio;
  final r = await http.get(Uri.base.resolve('mat/api/meus'), headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) return MeusMateriais.vazio;
  return MeusMateriais.fromJson(jsonDecode(utf8.decode(r.bodyBytes)));
});

/// Pagina lida AGORA neste aparelho (rel -> pagina), na ordem de leitura: o "Continuar lendo"
/// atualiza na hora em que o leitor fecha, sem esperar o servidor responder.
final paginasLidasProvider = StateProvider<Map<String, int>>((ref) => {});

void _marcarLeitura(WidgetRef ref, Material_ m, int pagina) {
  final atual = Map<String, int>.of(ref.read(paginasLidasProvider))..remove(m.rel);
  atual[m.rel] = pagina; // o ultimo lido fica no fim do mapa = primeiro da fileira
  ref.read(paginasLidasProvider.notifier).state = atual;
}

/// acao: lido | tirar_lido | favoritar | desfavoritar
Future<void> meusMateriaisAcao(WidgetRef ref, String acao, Material_ m) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  try {
    await http.post(Uri.base.resolve('mat/api/meus'),
        headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
        body: jsonEncode({'acao': acao, 'url': m.url}));
  } catch (_) {}
  ref.invalidate(meusMateriaisProvider);
}

final materiaisDoItemProvider =FutureProvider.autoDispose.family<Map<String, List<Material_>>, String>(
    (ref, itemId) => _buscar(ref, 'mat/api/item/$itemId'));

/// videoaulas.online: contagem leve para o selo "PDF N" dos cartoes de subcolecao (so 1 nivel de subpasta)
final contagemMateriaisProvider = FutureProvider.family<int, String>((ref, itemId) async {
  final g = await _buscar(ref, 'mat/api/item/$itemId?prof=1');
  return g.values.fold<int>(0, (a, b) => a + b.length);
});

final gruposMateriaisProvider = FutureProvider.autoDispose.family<Map<String, List<Material_>>, String>(
    (ref, raiz) => _buscar(ref, 'mat/api/grupos?raiz=${Uri.encodeQueryComponent(raiz)}'));


IconData _icone(String tipo) => switch (tipo) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'ppt' || 'pptx' || 'pps' || 'ppsx' || 'odp' => Icons.slideshow_outlined,
      'xls' || 'xlsx' || 'xlsm' || 'csv' || 'ods' => Icons.table_chart_outlined,
      'doc' || 'docx' || 'odt' || 'rtf' || 'txt' => Icons.description_outlined,
      'zip' || 'rar' || '7z' => Icons.folder_zip_outlined,
      'png' || 'jpg' || 'jpeg' => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };

Color _cor(String tipo) => switch (tipo) {
      'pdf' => const Color(0xFFE5534B),
      'ppt' || 'pptx' || 'pps' || 'ppsx' || 'odp' => const Color(0xFFE5873B),
      'xls' || 'xlsx' || 'xlsm' || 'csv' || 'ods' => const Color(0xFF3FA66B),
      'doc' || 'docx' || 'odt' || 'rtf' || 'txt' => const Color(0xFF4A8FE0),
      _ => const Color(0xFFA9AEB2),
    };

/// Capa do PDF que preenche o cartao sem cortar nem distorcer: a pagina inteira no centro e,
/// atras, a propria capa ampliada e desfocada ocupando as sobras (capa deitada em cartao em pe).
class CapaPdf extends StatelessWidget {
  final String url;
  const CapaPdf(this.url, {super.key});
  @override
  Widget build(BuildContext context) {
    final src = Uri.base.resolve(url).toString();
    return Image.network(src,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (_, child, frame, sincrono) => frame == null && !sincrono
            ? const SizedBox.shrink()
            : Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: Color(0xFF0B0C0E)),
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Image.network(src, fit: BoxFit.cover, filterQuality: FilterQuality.low),
                  ),
                ),
                const ColoredBox(color: Color(0x66000000)),
                child,
              ]),
        errorBuilder: (_, __, ___) => const SizedBox.shrink());
  }
}

/// Cartao de um material: miniatura da 1a pagina (PDF) ou icone do tipo.
class MaterialCard extends ConsumerStatefulWidget {
  final Material_ m;
  final double largura;
  const MaterialCard(this.m, {this.largura = 130, super.key});
  @override
  ConsumerState<MaterialCard> createState() => _MaterialCardState();
}

class _MaterialCardState extends ConsumerState<MaterialCard> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = widget.m;
    final fav = (ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio).favorito(m);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: () => abrirMaterial(m, context, ref),
        child: SizedBox(
          width: widget.largura,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 0.75,
                child: Container(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: cs.primary.withValues(alpha: hover ? 1 : 0), width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(child: Icon(_icone(m.tipo), size: 48, color: _cor(m.tipo))),
                      // capa inteira e centralizada dentro do cartao (sem cortar capa deitada);
                      // o fundo escuro cobre o icone e preenche as sobras
                      if (m.miniatura != null) CapaPdf(m.miniatura!),
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: _cor(m.tipo), borderRadius: BorderRadius.circular(3)),
                          child: Text(m.tipo.toUpperCase(),
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                      // favorito: coracao no canto de baixo (sempre visivel quando marcado)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: AnimatedOpacity(
                          opacity: fav || hover ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: fav ? 'Tirar dos favoritos' : 'Adicionar aos favoritos',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(fav ? Icons.star : Icons.star_border,
                                  size: 18, color: fav ? cs.primary : Colors.white),
                              onPressed: () => meusMateriaisAcao(ref, fav ? 'desfavoritar' : 'favoritar', m),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(m.nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              Text(m.tamanhoTxt, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _grupo(BuildContext context, String titulo, List<Material_> itens) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        if (titulo.isNotEmpty)
          Text(titulo.replaceAll('/', '  ›  '), style: Theme.of(context).textTheme.titleMedium),
        Wrap(spacing: 14, runSpacing: 16, children: itens.map((m) => MaterialCard(m)).toList()),
      ],
    ),
  );
}

/// Secao "Materiais" dentro da tela de um curso/aula (so aparece se a pasta tiver arquivos).
class MateriaisDoItem extends ConsumerWidget {
  final String itemId;
  final EdgeInsets padding;
  const MateriaisDoItem({required this.itemId, required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(materiaisDoItemProvider(itemId)).value ?? {};
    if (g.isEmpty) return const SizedBox.shrink();
    final total = g.values.fold<int>(0, (a, b) => a + b.length);
    return Padding(
      padding: padding.copyWith(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text('Materiais ($total)', style: Theme.of(context).textTheme.titleLarge),
          ...g.entries.map((e) => _grupo(context, e.key, e.value)),
        ],
      ),
    );
  }
}

/// Tela "Biblioteca de PDFs": temas (grupos criados pelo usuario) + pastas do NAS sem videoaulas.
class MateriaisScreen extends ConsumerStatefulWidget {
  final bool embutida;
  const MateriaisScreen({this.embutida = false, super.key});
  @override
  ConsumerState<MateriaisScreen> createState() => _MateriaisScreenState();
}

final temasProvider = FutureProvider.autoDispose<List<Tema>>((ref) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.get(Uri.base.resolve('mat/api/temas'), headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) return [];
  return ((jsonDecode(utf8.decode(r.bodyBytes))['temas'] as List?) ?? []).map((e) => Tema.fromJson(e)).toList();
});

final avulsosProvider = FutureProvider.autoDispose.family<Map<String, List<Material_>>, String>(
    (ref, raiz) => _buscar(ref, 'mat/api/avulsos?raiz=${Uri.encodeQueryComponent(raiz)}'));

/// materiais excluidos da visualizacao (so administrador; os arquivos continuam no NAS)
final ocultosProvider =
    FutureProvider.autoDispose<Map<String, List<Material_>>>((ref) => _buscar(ref, 'mat/api/ocultos'));

/// Exclui da biblioteca (ou restaura). Nao apaga nada do NAS: so deixa de aparecer para todos.
Future<void> _ocultar(BuildContext context, WidgetRef ref, Material_ m, {bool mostrar = false}) async {
  if (!mostrar) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Excluir "${m.nome}" da biblioteca?'),
        content: const Text('O material deixa de aparecer para todos os usuários do videoaulas.online.\n'
            'O arquivo NÃO é apagado do NAS — ele só deixa de aparecer na biblioteca.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Excluir da biblioteca')),
        ],
      ),
    );
    if (ok != true) return;
  }
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.post(Uri.base.resolve('mat/api/ocultar'),
      headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
      body: jsonEncode({'acao': mostrar ? 'mostrar' : 'ocultar', 'url': m.url}));
  ref.invalidate(avulsosProvider);
  ref.invalidate(ocultosProvider);
  ref.invalidate(temasProvider);
  ref.invalidate(meusMateriaisProvider);
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(r.statusCode != 200
            ? 'Não foi possível concluir (erro ${r.statusCode}).'
            : mostrar
                ? 'Restaurado: ${m.nome}'
                : 'Excluído da biblioteca: ${m.nome} (o arquivo continua no NAS)')));
  }
}

class Tema {
  final String id, nome;
  final List<Material_> arquivos;
  Tema.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        nome = j['nome'],
        arquivos = ((j['arquivos'] as List?) ?? []).map((e) => Material_.fromJson(e)).toList();
}

Future<String?> _postTema(WidgetRef ref, Map<String, dynamic> corpo) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.post(Uri.base.resolve('mat/api/temas'),
      headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
      body: jsonEncode(corpo));
  ref.invalidate(temasProvider);
  if (r.statusCode == 200) return null;
  try {
    return jsonDecode(utf8.decode(r.bodyBytes))['erro']?.toString();
  } catch (_) {
    return 'Erro ${r.statusCode}';
  }
}

Future<String?> _pedirTexto(BuildContext context, String titulo, {String inicial = ''}) {
  final c = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(titulo),
      content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(d, v.trim())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Salvar')),
      ],
    ),
  );
}

/// Reclassificar: o PDF passa a aparecer em outra colecao/grupo da Biblioteca. O arquivo NAO sai do lugar no NAS.
Future<void> _reclassificar(BuildContext context, WidgetRef ref, Material_ m, String raizAtual, String grupoAtual) async {
  final destino = await showDialog<(String, String)>(
    context: context,
    builder: (_) => _Reclassificar(m: m, raiz: raizAtual, grupo: grupoAtual),
  );
  if (destino == null || !context.mounted) return;
  final erro = await _postReclass(ref, {'url': m.url, 'raiz': destino.$1, 'grupo': destino.$2});
  if (context.mounted) _aviso(context, erro ?? 'Reclassificado. O arquivo continua no mesmo lugar no NAS.');
}

Future<String?> _postReclass(WidgetRef ref, Map<String, dynamic> corpo) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.post(Uri.base.resolve('mat/api/reclassificar'),
      headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
      body: jsonEncode(corpo));
  ref.invalidate(avulsosProvider);
  if (r.statusCode == 200) return null;
  try {
    return jsonDecode(utf8.decode(r.bodyBytes))['erro']?.toString();
  } catch (_) {
    return 'Erro ${r.statusCode}';
  }
}

String _semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const para = 'aaaaaeeeeiiiiooooouuuucaaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? para[i] : ch);
  }
  return b.toString();
}

class _Reclassificar extends ConsumerStatefulWidget {
  final Material_ m;
  final String raiz, grupo;
  const _Reclassificar({required this.m, required this.raiz, required this.grupo});
  @override
  ConsumerState<_Reclassificar> createState() => _ReclassificarState();
}

class _ReclassificarState extends ConsumerState<_Reclassificar> {
  late String raiz = widget.raiz;
  late final grupo = TextEditingController(text: widget.grupo);

  @override
  void dispose() {
    grupo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final raizes = ref.watch(raizesProvider).value ?? [];
    final caminhoGrupo = <String, String>{
      for (final g in ref.watch(menuGruposProvider).value?['biblioteca'] ?? const <GrupoMenu>[])
        for (final i in g.itens) i: g.nome,
    };
    final grupos = (ref.watch(avulsosProvider(raiz)).value?.keys.where((k) => k.isNotEmpty).toList() ?? [])..sort();
    final filtro = grupo.text.toLowerCase();
    final sugestoes = grupos.where((g) => filtro.isEmpty || g.toLowerCase().contains(filtro)).take(40).toList();
    return AlertDialog(
      title: Text('Reclassificar "${widget.m.nome}"'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            // videoaulas.online: combo com pesquisa; mostra o caminho no menu (Grupo › Subgrupo › Coleção)
            LayoutBuilder(
              builder: (context, c) => DropdownMenu<String>(
                width: c.maxWidth,
                menuHeight: 320,
                initialSelection: raizes.any((r) => r.pasta == raiz) ? raiz : null,
                label: const Text('Coleção (digite para pesquisar)'),
                leadingIcon: const Icon(Icons.search, size: 20),
                enableFilter: true,
                enableSearch: true,
                requestFocusOnTap: true,
                filterCallback: (entries, q) {
                  final f = _semAcento(q.trim());
                  if (f.isEmpty) return entries;
                  return entries.where((e) => _semAcento(e.label).contains(f)).toList();
                },
                dropdownMenuEntries: [
                  for (final r in raizes)
                    DropdownMenuEntry(
                      value: r.pasta,
                      label: [...?caminhoGrupo[r.pasta]?.split('/'), r.nome].join(' › '),
                      leadingIcon: const Icon(Icons.folder_outlined, size: 18),
                    ),
                ],
                onSelected: (v) => setState(() => raiz = v ?? raiz),
              ),
            ),
            TextField(
              controller: grupo,
              decoration: const InputDecoration(
                labelText: 'Grupo (escolha abaixo ou digite um novo)',
                hintText: 'ex.: 1ª Fase › Penal',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            Expanded(
              child: ListView(
                children: sugestoes
                    .map((g) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.folder_outlined, size: 18),
                          title: Text(g.replaceAll('/', '  ›  ')),
                          selected: g == grupo.text,
                          onTap: () => setState(() => grupo.text = g),
                        ))
                    .toList(),
              ),
            ),
            Text('Só muda onde o PDF aparece na Biblioteca. O arquivo não é movido no NAS.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (raiz, grupo.text.trim().replaceAll(RegExp(r'\s*›\s*'), '/'))),
          child: const Text('Reclassificar'),
        ),
      ],
    );
  }
}

Future<void> _adicionarAoTema(BuildContext context, WidgetRef ref, Material_ m) async {
  final temas = await ref.read(temasProvider.future);
  if (!context.mounted) return;
  final escolha = await showDialog<String>(
    context: context,
    builder: (d) => SimpleDialog(
      title: Text('Adicionar "${m.nome}" ao tema'),
      children: [
        ...temas.map((t) => SimpleDialogOption(onPressed: () => Navigator.pop(d, t.id), child: Text(t.nome))),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, '__novo__'),
          child: const Row(children: [Icon(Icons.add, size: 18), SizedBox(width: 8), Text('Novo tema…')]),
        ),
      ],
    ),
  );
  if (escolha == null || !context.mounted) return;
  var id = escolha;
  if (escolha == '__novo__') {
    final nome = await _pedirTexto(context, 'Nome do novo tema');
    if (nome == null || nome.isEmpty) return;
    await _postTema(ref, {'acao': 'criar', 'nome': nome});
    final novos = await ref.read(temasProvider.future);
    id = novos.lastWhere((t) => t.nome == nome).id;
  }
  final erro = await _postTema(ref, {'acao': 'adicionar', 'id': id, 'url': m.url});
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(erro ?? 'Adicionado ao tema.')));
  }
}

/// Pastas da Biblioteca (raizes no NAS); tambem aparecem como subitens no menu lateral.
const bibliotecaRaizes = ['OAB', 'Nata', 'Meus PDFs', 'Contabilidade', 'Direito Tributário', 'Legislação Tributária'];
const bibliotecaFavoritos = '__favoritos__';

/// Pasta aberta na Biblioteca (comum entre a tela e o menu lateral).
final bibliotecaRaizProvider = StateProvider<String>((ref) => 'OAB');

/// Grupos do menu lateral recolhidos. As pastas (chaves 'g_...') sempre comecam fechadas ao abrir o portal;
/// as secoes (Biblioteca, Videoaulas) lembram o estado neste navegador.
final menuRecolhidoProvider = StateProvider.family<bool, String>(
    (ref, k) => k.startsWith('g_') || web.window.localStorage.getItem('va_rec_$k') == '1');

void alternarMenuRecolhido(WidgetRef ref, String k) {
  final v = !ref.read(menuRecolhidoProvider(k));
  web.window.localStorage.setItem('va_rec_$k', v ? '1' : '0');
  ref.read(menuRecolhidoProvider(k).notifier).state = v;
}

/// Expandir tudo / Recolher tudo: abre ou fecha todas as pastas (e subpastas) de uma secao do menu.
void menuExpandirTudo(WidgetRef ref, String secao, bool abrir) {
  final grupos = ref.read(menuGruposProvider).value?[secao] ?? const <GrupoMenu>[];
  final caminhos = <String>{};
  for (final g in grupos) {
    final partes = g.nome.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    for (var i = 1; i <= partes.length; i++) {
      caminhos.add(partes.sublist(0, i).join('/'));
    }
  }
  for (final c in caminhos) {
    ref.read(menuRecolhidoProvider('g_${secao}_$c').notifier).state = !abrir;
  }
  // abrir tudo tambem abre a propria secao
  if (abrir && ref.read(menuRecolhidoProvider(secao))) alternarMenuRecolhido(ref, secao);
}

/// Botao ao lado de "Biblioteca"/"Videoaulas": recolhe tudo se alguma pasta estiver aberta; senao expande tudo.
class BotaoExpandirTudo extends ConsumerWidget {
  final String secao;
  const BotaoExpandirTudo(this.secao, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grupos = ref.watch(menuGruposProvider).value?[secao] ?? const <GrupoMenu>[];
    if (grupos.isEmpty) return const SizedBox.shrink();
    final algumAberto = grupos.any((g) {
      final partes = g.nome.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
      return partes.isNotEmpty && !ref.watch(menuRecolhidoProvider('g_${secao}_${partes.first}'));
    });
    final cor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75);
    return IconButton(
      tooltip: algumAberto ? 'Fechar todas as pastas' : 'Abrir todas as pastas',
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: EdgeInsets.zero,
      icon: Icon(algumAberto ? Icons.unfold_less_rounded : Icons.unfold_more_rounded, color: cor),
      onPressed: () => menuExpandirTudo(ref, secao, !algumAberto),
    );
  }
}

/// Colecao da Biblioteca: uma pasta do NAS com o nome que aparece no menu.
class RaizBib {
  final String pasta;
  final String nome;
  const RaizBib(this.pasta, this.nome);
}

/// Colecoes da Biblioteca na ordem do menu (o administrador muda pelo "⋯" do grupo Biblioteca).
List<RaizBib> _raizesDoJson(List? l) =>
    (l ?? []).map((e) => RaizBib(e['pasta'].toString(), (e['nome'] ?? e['pasta']).toString())).toList();

/// videoaulas.online: depois de renomear/excluir, a lista devolvida pelo servidor entra na hora ([definir]).
class RaizesNotifier extends AsyncNotifier<List<RaizBib>> {
  @override
  Future<List<RaizBib>> build() async {
    final padrao = bibliotecaRaizes.map((r) => RaizBib(r, r)).toList();
    try {
      final token = ref.read(userProvider)?.credentials.token ?? '';
      final r =
          await http.get(Uri.base.resolve('mat/api/raizes'), headers: {'Authorization': 'MediaBrowser Token="$token"'});
      if (r.statusCode != 200) return padrao;
      return _raizesDoJson(jsonDecode(utf8.decode(r.bodyBytes))['raizes'] as List?);
    } catch (_) {
      return padrao;
    }
  }

  void definir(List<RaizBib> l) => state = AsyncData(l);
}

final raizesProvider = AsyncNotifierProvider<RaizesNotifier, List<RaizBib>>(RaizesNotifier.new);

Future<String?> _postRaiz(WidgetRef ref, Map<String, dynamic> corpo) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.post(Uri.base.resolve('mat/api/raizes'),
      headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
      body: jsonEncode(corpo));
  if (r.statusCode == 200) {
    try {
      final l = jsonDecode(utf8.decode(r.bodyBytes))['raizes'] as List?;
      if (l != null) {
        ref.read(raizesProvider.notifier).definir(_raizesDoJson(l));
        return null;
      }
    } catch (_) {}
    ref.invalidate(raizesProvider);
    return null;
  }
  ref.invalidate(raizesProvider);
  try {
    return jsonDecode(utf8.decode(r.bodyBytes))['erro']?.toString();
  } catch (_) {
    return 'Erro ${r.statusCode}';
  }
}

void _aviso(BuildContext context, String texto) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(texto)));

/// "⋯" do grupo Biblioteca no menu lateral (so administrador).
Widget menuColecoes(BuildContext context, WidgetRef ref) => PopupMenuButton<String>(
      tooltip: 'Coleções da Biblioteca',
      icon: const Icon(Icons.more_horiz, size: 18),
      onSelected: (v) {
        if (v == 'add') adicionarColecao(context, ref);
        if (v == 'ger') gerenciarColecoes(context, ref);
        if (v == 'novo') novoSubgrupo(context, ref, 'biblioteca', '');
        if (v == 'grupos') {
          final cols = ref.read(raizesProvider).value ?? [];
          gerenciarGrupos(context, ref,
              secao: 'biblioteca', titulo: 'Biblioteca', itens: cols.map((r) => (r.pasta, r.nome)).toList());
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
            value: 'add',
            child: ListTile(dense: true, leading: Icon(Icons.create_new_folder_outlined), title: Text('Adicionar coleção…'))),
        PopupMenuItem(
            value: 'ger',
            child: ListTile(dense: true, leading: Icon(Icons.tune), title: Text('Gerenciar coleções…'))),
        PopupMenuItem(
            value: 'novo',
            child: ListTile(dense: true, leading: Icon(Icons.create_new_folder_outlined), title: Text('Novo grupo…'))),
        PopupMenuItem(
            value: 'grupos',
            child: ListTile(dense: true, leading: Icon(Icons.account_tree_outlined), title: Text('Grupos…'))),
      ],
    );

/// Escolhe uma pasta do NAS e a coloca na Biblioteca (a pasta nao e criada nem alterada no NAS).
Future<void> adicionarColecao(BuildContext context, WidgetRef ref) async {
  final pasta = await showDialog<String>(context: context, builder: (_) => const _EscolherPasta());
  if (pasta == null || pasta.isEmpty || !context.mounted) return;
  final nome = await _pedirTexto(context, 'Nome da coleção no menu', inicial: pasta.split('/').last);
  if (nome == null || nome.isEmpty) return;
  final erro = await _postRaiz(ref, {'acao': 'adicionar', 'pasta': pasta, 'nome': nome});
  if (!context.mounted) return;
  if (erro == null) ref.read(bibliotecaRaizProvider.notifier).state = pasta;
  _aviso(context, erro ?? 'Coleção "$nome" adicionada. Os PDFs aparecem em alguns minutos.');
}

class _EscolherPasta extends ConsumerStatefulWidget {
  const _EscolherPasta();
  @override
  ConsumerState<_EscolherPasta> createState() => _EscolherPastaState();
}

class _EscolherPastaState extends ConsumerState<_EscolherPasta> {
  String rel = '';
  List<String>? pastas;

  @override
  void initState() {
    super.initState();
    _carregar('');
  }

  Future<void> _carregar(String r) async {
    setState(() {
      rel = r;
      pastas = null;
    });
    try {
      final token = ref.read(userProvider)?.credentials.token ?? '';
      final resp = await http.get(Uri.base.resolve('mat/api/pastas?rel=${Uri.encodeQueryComponent(r)}'),
          headers: {'Authorization': 'MediaBrowser Token="$token"'});
      final l = (jsonDecode(utf8.decode(resp.bodyBytes))['pastas'] as List?) ?? [];
      if (mounted && rel == r) setState(() => pastas = l.map((e) => e.toString()).toList());
    } catch (_) {
      if (mounted) setState(() => pastas = []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final partes = rel.isEmpty ? <String>[] : rel.split('/');
    return AlertDialog(
      title: const Text('Adicionar coleção à Biblioteca'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              TextButton(onPressed: () => _carregar(''), child: const Text('NAS')),
              for (var i = 0; i < partes.length; i++) ...[
                const Icon(Icons.chevron_right, size: 16),
                TextButton(
                    onPressed: () => _carregar(partes.sublist(0, i + 1).join('/')), child: Text(partes[i])),
              ],
            ]),
            const Divider(height: 8),
            Expanded(
              child: pastas == null
                  ? const Center(child: CircularProgressIndicator())
                  : pastas!.isEmpty
                      ? const Center(child: Text('Nenhuma subpasta aqui.'))
                      : ListView(
                          children: pastas!
                              .map((p) => ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.folder_outlined),
                                    title: Text(p),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => _carregar(rel.isEmpty ? p : '$rel/$p'),
                                  ))
                              .toList(),
                        ),
            ),
            const SizedBox(height: 6),
            Text('A pasta não é criada nem alterada no NAS: ela só passa a aparecer na Biblioteca.',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: rel.isEmpty ? null : () => Navigator.pop(context, rel),
          icon: const Icon(Icons.add, size: 18),
          label: Text(rel.isEmpty ? 'Escolha uma pasta' : 'Adicionar "${partes.last}"'),
        ),
      ],
    );
  }
}

/// Renomear, mudar a ordem e tirar colecoes da Biblioteca (nada e apagado do NAS).
Future<void> gerenciarColecoes(BuildContext context, WidgetRef ref) =>
    showDialog(context: context, builder: (_) => const _GerenciarColecoes());

class _GerenciarColecoes extends ConsumerWidget {
  const _GerenciarColecoes();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raizes = ref.watch(raizesProvider);
    Future<void> acao(Map<String, dynamic> corpo) async {
      final erro = await _postRaiz(ref, corpo);
      if (erro != null && context.mounted) _aviso(context, erro);
    }

    return AlertDialog(
      title: const Text('Coleções da Biblioteca'),
      content: SizedBox(
        width: 560,
        child: raizes.when(
          loading: () => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Não foi possível carregar: $e'),
          data: (l) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < l.length; i++)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(l[i].nome),
                        subtitle: l[i].nome == l[i].pasta ? null : Text('NAS: ${l[i].pasta}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: 'Subir',
                              icon: const Icon(Icons.arrow_upward, size: 18),
                              onPressed: i == 0 ? null : () => acao({'acao': 'subir', 'pasta': l[i].pasta})),
                          IconButton(
                              tooltip: 'Descer',
                              icon: const Icon(Icons.arrow_downward, size: 18),
                              onPressed:
                                  i == l.length - 1 ? null : () => acao({'acao': 'descer', 'pasta': l[i].pasta})),
                          IconButton(
                              tooltip: 'Renomear no menu',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () async {
                                final n = await _pedirTexto(context, 'Nome da coleção no menu', inicial: l[i].nome);
                                if (n != null && n.isNotEmpty) await acao({'acao': 'renomear', 'pasta': l[i].pasta, 'nome': n});
                              }),
                          IconButton(
                              tooltip: 'Tirar da Biblioteca (não apaga do NAS)',
                              icon: const Icon(Icons.remove_circle_outline, size: 18),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (d) => AlertDialog(
                                    title: Text('Tirar "${l[i].nome}" da Biblioteca?'),
                                    content: const Text(
                                        'A coleção some do menu e da Biblioteca. A pasta e os PDFs continuam no NAS; dá para adicionar de novo depois.'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                                      FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Tirar')),
                                    ],
                                  ),
                                );
                                if (ok == true) await acao({'acao': 'remover', 'pasta': l[i].pasta});
                              }),
                        ]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => adicionarColecao(context, ref),
          icon: const Icon(Icons.create_new_folder_outlined, size: 18),
          label: const Text('Adicionar coleção…'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
      ],
    );
  }
}

// ---- grupos do menu lateral (Videoaulas e Biblioteca): so organizam o menu, nada muda no Jellyfin ou no NAS ----
class GrupoMenu {
  final String nome;
  final List<String> itens; // videoaulas: id da biblioteca; biblioteca: pasta da colecao
  GrupoMenu(this.nome, this.itens);
  Map<String, dynamic> toJson() => {'nome': nome, 'itens': itens};
}

Map<String, List<GrupoMenu>> _gruposDoJson(Map? s) => (s ?? {}).map((k, v) => MapEntry(
    k.toString(),
    (v as List)
        .map((g) => GrupoMenu(g['nome'].toString(), ((g['itens'] as List?) ?? []).map((e) => e.toString()).toList()))
        .toList()));

class MenuGruposNotifier extends AsyncNotifier<Map<String, List<GrupoMenu>>> {
  @override
  Future<Map<String, List<GrupoMenu>>> build() async {
    try {
      final token = ref.watch(userProvider)?.credentials.token ?? '';
      if (token.isEmpty) return {};
      final r = await http.get(Uri.base.resolve('mat/api/menu-grupos'),
          headers: {'Authorization': 'MediaBrowser Token="$token"'});
      if (r.statusCode != 200) return {};
      return _gruposDoJson(jsonDecode(utf8.decode(r.bodyBytes))['secoes'] as Map?);
    } catch (_) {
      return {};
    }
  }

  void definir(Map<String, List<GrupoMenu>> g) => state = AsyncData(g);
}

/// secao ('videoaulas' | 'biblioteca') -> grupos na ordem do menu
final menuGruposProvider =
    AsyncNotifierProvider<MenuGruposNotifier, Map<String, List<GrupoMenu>>>(MenuGruposNotifier.new);

class _NoGrupo {
  final String nome, caminho;
  final List<_NoGrupo> filhos = [];
  final List<String> itens = [];
  _NoGrupo(this.nome, this.caminho);
  bool contem(Set<String> chaves) => itens.any(chaves.contains) || filhos.any((f) => f.contem(chaves));
  bool get vazio => itens.isEmpty && filhos.every((f) => f.vazio);
}

/// Monta o menu de uma secao em arvore: grupos (e subgrupos "Pai/Filho") recolhiveis com seus itens e,
/// depois, os itens sem grupo. [itens] = (chave, widget) na ordem original.
List<Widget> menuAgrupado(
  WidgetRef ref,
  String secao,
  List<(String, Widget)> itens, {
  Set<String> selecionados = const {},
  // videoaulas.online: PDFs ligados ("g:<grupo>" ou chave do item) -> folhas "PDF" ja montadas
  Map<String, List<Widget>> pdfs = const {},
  // item ligado a PDFs: (nome da pasta, widget do item rotulado "Videoaulas")
  Map<String, (String, Widget)> pastaItem = const {},
}) {
  final grupos = ref.watch(menuGruposProvider).value?[secao] ?? const <GrupoMenu>[];
  if (grupos.isEmpty) return itens.map((e) => e.$2).toList();
  // grupo sem itens (ex.: subgrupo recem-criado) so aparece para o administrador
  final admin = ref.watch(userProvider)?.policy?.isAdministrator == true;
  bool mostra(_NoGrupo f) => admin || !f.vazio;
  final porChave = {for (final e in itens) e.$1: e.$2};
  // arvore pelos nomes com "/"
  final raiz = _NoGrupo('', '');
  final nos = <String, _NoGrupo>{'': raiz};
  _NoGrupo no(String caminho) {
    final existente = nos[caminho];
    if (existente != null) return existente;
    final i = caminho.lastIndexOf('/');
    final pai = no(i < 0 ? '' : caminho.substring(0, i));
    final n = _NoGrupo(caminho.substring(i + 1), caminho);
    pai.filhos.add(n);
    return nos[caminho] = n;
  }

  final usados = <String>{};
  for (final g in grupos) {
    final caminho = g.nome.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).join('/');
    if (caminho.isEmpty) continue;
    final n = no(caminho);
    for (final c in g.itens) {
      if (porChave.containsKey(c) && usados.add(c)) n.itens.add(c);
    }
  }

  // pasta montada pelo app (Videoaulas / curso com PDF): sem ⋯ de grupo
  Widget pastaSintetica(String caminho, String nome, List<Widget> filhos) {
    final k = 'g_${secao}_$caminho';
    final rec = ref.watch(menuRecolhidoProvider(k));
    return _ArvoreGrupo(
      secao: secao,
      caminho: caminho,
      nome: nome,
      recolhido: rec,
      destaque: false,
      acoes: false,
      aoAlternar: () => alternarMenuRecolhido(ref, k),
      filhos: rec ? const [] : filhos,
    );
  }

  Widget item(String pai, String c) {
    final p = pdfs[c], pi = pastaItem[c];
    if (p == null || p.isEmpty || pi == null) return porChave[c]!;
    return pastaSintetica('$pai/#$c', pi.$1, [pi.$2, ...p]);
  }

  Widget desenhar(_NoGrupo n) {
    final k = 'g_${secao}_${n.caminho}';
    final rec = ref.watch(menuRecolhidoProvider(k));
    // colecoes do proprio grupo antes das subpastas: assim nao parecem estar dentro da subpasta de cima
    // grupo com uma unica videoaula que tem PDFs: "Videoaulas" e "PDF" ficam direto no grupo
    // (sem a pasta repetida com o nome do curso dentro dele)
    final unico = n.filhos.where(mostra).isEmpty && n.itens.length == 1 ? n.itens.first : null;
    final pUnico = unico == null ? null : pdfs[unico];
    final normais = unico != null && pUnico != null && pUnico.isNotEmpty && pastaItem[unico] != null
        ? [pastaItem[unico]!.$2, ...pUnico]
        : [
            ...n.itens.map((c) => item(n.caminho, c)),
            ...n.filhos.where(mostra).map(desenhar),
          ];
    final p = pdfs['g:${n.caminho}'];
    return _ArvoreGrupo(
      secao: secao,
      caminho: n.caminho,
      nome: n.nome,
      recolhido: rec,
      destaque: rec && n.contem(selecionados),
      aoAlternar: () => alternarMenuRecolhido(ref, k),
      filhos: rec
          ? const []
          : p == null || p.isEmpty
              ? normais
              : [pastaSintetica('${n.caminho}/#videos', 'Videoaulas', normais), ...p],
    );
  }

  return [
    ...raiz.filhos.where(mostra).map(desenhar),
    ...itens.where((e) => !usados.contains(e.$1)).map((e) => item('', e.$1)),
  ];
}

/// No da arvore do menu: seta + pasta + nome; os filhos ficam recuados com uma linha-guia a esquerda.
/// Administrador: "⋯" ao passar o mouse com Renomear e Excluir.
class _ArvoreGrupo extends ConsumerStatefulWidget {
  final String secao, caminho, nome;
  final bool recolhido, destaque;
  final bool acoes; // false = pasta montada pelo app (sem renomear/excluir)
  final VoidCallback aoAlternar;
  final List<Widget> filhos;
  const _ArvoreGrupo(
      {this.acoes = true,
      required this.secao,
      required this.caminho,
      required this.nome,
      required this.recolhido,
      required this.destaque,
      required this.aoAlternar,
      required this.filhos});

  @override
  ConsumerState<_ArvoreGrupo> createState() => _ArvoreGrupoState();
}

class _ArvoreGrupoState extends ConsumerState<_ArvoreGrupo> {
  bool sobre = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cor = widget.destaque ? cs.primary : cs.onSurface.withValues(alpha: 0.85);
    final admin = ref.watch(userProvider)?.policy?.isAdministrator == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => sobre = true),
          onExit: (_) => setState(() => sobre = false),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: widget.aoAlternar,
            child: Padding(
              // no celular (toque) linhas mais altas para o dedo; no computador, compactas
              padding: menuDeToque(context) ? const EdgeInsets.fromLTRB(4, 11, 8, 11) : const EdgeInsets.fromLTRB(4, 4, 8, 4),
              child: Row(children: [
                Icon(widget.recolhido ? Icons.chevron_right : Icons.expand_more, size: 18, color: cor),
                const SizedBox(width: 4),
                Icon(widget.recolhido ? Icons.folder_outlined : Icons.folder_open_outlined, size: 20, color: cor),
                const SizedBox(width: 10),
                Expanded(
                  child: TextoComDica(widget.nome,
                      style: TextStyle(fontWeight: FontWeight.w600, color: cor, fontSize: 14)),
                ),
                // videoaulas.online: o "⋮" do grupo fica sempre visivel (antes so ao passar o mouse; pedido de 08/12/2026)
                if (admin && widget.acoes)
                  SizedBox(
                    height: 20,
                    child: PopupMenuButton<String>(
                      tooltip: 'Opções do grupo',
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      iconColor: sobre ? cor : cor.withValues(alpha: 0.45),
                      icon: const Icon(Icons.more_vert),
                      onSelected: (v) => switch (v) {
                        'sub' => novoSubgrupo(context, ref, widget.secao, widget.caminho),
                        'pdf' => ligarPdfs(context, ref, chave: 'g:${widget.caminho}', nome: widget.nome),
                        'ren' => renomearGrupo(context, ref, widget.secao, widget.caminho),
                        _ => excluirGrupo(context, ref, widget.secao, widget.caminho),
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'sub',
                            child: ListTile(
                                dense: true, leading: Icon(Icons.create_new_folder_outlined), title: Text('Novo subgrupo…'))),
                        const PopupMenuItem(
                            value: 'ren',
                            child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text('Renomear'))),
                        const PopupMenuItem(
                            value: 'exc',
                            child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text('Excluir'))),
                      ],
                    ),
                  ),
              ]),
            ),
          ),
        ),
        if (widget.filhos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Container(
              decoration: BoxDecoration(border: Border(left: BorderSide(color: cs.outlineVariant, width: 1))),
              padding: const EdgeInsets.only(left: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.filhos),
            ),
          ),
      ],
    );
  }
}

Future<String?> _gravarGrupos(WidgetRef ref, String secao, List<GrupoMenu> grupos) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  try {
    final r = await http.post(Uri.base.resolve('mat/api/menu-grupos'),
        headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
        body: jsonEncode({'secao': secao, 'grupos': grupos.map((g) => g.toJson()).toList()}));
    if (r.statusCode == 200) {
      try {
        ref.read(menuGruposProvider.notifier).definir(_gruposDoJson(jsonDecode(utf8.decode(r.bodyBytes))['secoes'] as Map?));
      } catch (_) {
        ref.invalidate(menuGruposProvider);
      }
      return null;
    }
    ref.invalidate(menuGruposProvider);
    try {
      return jsonDecode(utf8.decode(r.bodyBytes))['erro']?.toString();
    } catch (_) {
      return 'Erro ${r.statusCode}';
    }
  } catch (e) {
    return 'Não foi possível gravar: $e';
  }
}

Future<List<GrupoMenu>> _gruposAtuais(WidgetRef ref, String secao) async =>
    ((await ref.read(menuGruposProvider.future))[secao] ?? [])
        .map((g) => GrupoMenu(g.nome, List.of(g.itens)))
        .toList();

String _limparCaminho(String t) => t.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).join('/');

/// videoaulas.online: PDFs ligados a um grupo ("g:<caminho>") ou a uma biblioteca de videoaulas (id).
/// Chave -> pastas das colecoes da Biblioteca (secao "vinculos" do menu-grupos).
Map<String, List<String>> vinculosPdf(WidgetRef ref) => {
      for (final g in ref.watch(menuGruposProvider).value?['vinculos'] ?? const <GrupoMenu>[]) g.nome: g.itens,
    };

/// "⋯" do grupo/videoaula: escolher as colecoes de PDF que ficam dentro dela no menu
/// (saem da secao Biblioteca do menu; continuam na tela da Biblioteca).
Future<void> ligarPdfs(BuildContext context, WidgetRef ref, {required String chave, required String nome}) async {
  final cols = await ref.read(raizesProvider.future);
  final atuais = await _gruposAtuais(ref, 'vinculos');
  final outros = {for (final g in atuais) if (g.nome != chave) ...g.itens};
  final marcadas = {...?atuais.firstWhereOrNull((g) => g.nome == chave)?.itens};
  if (!context.mounted) return;
  var filtro = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final lista = cols
            .where((r) => filtro.isEmpty || _semAcento('${r.nome} ${r.pasta}').contains(_semAcento(filtro)))
            .toList();
        return AlertDialog(
          title: Text('PDFs de "$nome"'),
          content: SizedBox(
            width: 480,
            height: 420,
            child: Column(children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Pesquisar coleção…', prefixIcon: Icon(Icons.search, size: 18), isDense: true),
                onChanged: (v) => set(() => filtro = v.trim()),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(children: [
                  for (final r in lista)
                    CheckboxListTile(
                      dense: true,
                      value: marcadas.contains(r.pasta),
                      title: Text(r.nome),
                      subtitle: Text(outros.contains(r.pasta) ? '${r.pasta} · já ligada a outra videoaula' : r.pasta,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      onChanged: (v) => set(() => v == true ? marcadas.add(r.pasta) : marcadas.remove(r.pasta)),
                    ),
                ]),
              ),
              const SizedBox(height: 6),
              Text('As coleções marcadas aparecem como "PDF" dentro desta videoaula no menu.',
                  style: TextStyle(fontSize: 12, color: Theme.of(d).colorScheme.onSurfaceVariant)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Gravar')),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  // uma colecao fica ligada a uma videoaula so: sai das outras
  final lista = [
    for (final g in atuais)
      if (g.nome != chave) GrupoMenu(g.nome, g.itens.where((p) => !marcadas.contains(p)).toList()),
    if (marcadas.isNotEmpty) GrupoMenu(chave, [for (final r in cols) if (marcadas.contains(r.pasta)) r.pasta]),
  ].where((g) => g.itens.isNotEmpty).toList();
  final erro = await _gravarGrupos(ref, 'vinculos', lista);
  if (context.mounted) _aviso(context, erro ?? (marcadas.isEmpty ? 'PDFs desligados de "$nome".' : 'PDFs de "$nome" gravados.'));
}

/// "⋯" do grupo no menu: criar um subgrupo dentro dele (entra depois dos subgrupos que ja existem).
Future<void> novoSubgrupo(BuildContext context, WidgetRef ref, String secao, String caminho) async {
  final t = await _pedirTexto(
      context, caminho.isEmpty ? 'Nome do novo grupo' : 'Nome do novo subgrupo de "${caminho.split('/').last}"');
  if (t == null || !context.mounted) return;
  final nome = _limparCaminho(t.replaceAll('/', ' '));
  if (nome.isEmpty) return;
  final novo = caminho.isEmpty ? nome : '$caminho/$nome';
  final gs = await _gruposAtuais(ref, secao);
  if (gs.any((g) => g.nome.toLowerCase() == novo.toLowerCase())) {
    if (context.mounted) _aviso(context, 'Já existe o grupo "$nome".');
    return;
  }
  final ultimo = caminho.isEmpty ? -1 : gs.lastIndexWhere((g) => g.nome == caminho || g.nome.startsWith('$caminho/'));
  gs.insert(ultimo < 0 ? gs.length : ultimo + 1, GrupoMenu(novo, []));
  // o grupo pai abre para mostrar o subgrupo novo
  final k = 'g_${secao}_$caminho';
  if (caminho.isNotEmpty && ref.read(menuRecolhidoProvider(k))) alternarMenuRecolhido(ref, k);
  final erro = await _gravarGrupos(ref, secao, gs);
  if (context.mounted) {
    _aviso(
        context,
        erro ??
            '${caminho.isEmpty ? 'Grupo' : 'Subgrupo'} "$nome" criado. Para colocar itens nele: '
                '${secao == 'videoaulas' ? '"Mudar de grupo…" no ⋯ da videoaula' : '⋯ da Biblioteca › Grupos…'}.');
  }
}

/// "⋯" do grupo no menu: renomear (os subgrupos acompanham).
Future<void> renomearGrupo(BuildContext context, WidgetRef ref, String secao, String caminho) async {
  final partes = caminho.split('/');
  final t = await _pedirTexto(context, 'Nome do grupo', inicial: partes.last);
  if (t == null || !context.mounted) return;
  final nomeNovo = _limparCaminho(t.replaceAll('/', ' '));
  if (nomeNovo.isEmpty || nomeNovo == partes.last) return;
  final novo = [...partes.sublist(0, partes.length - 1), nomeNovo].join('/');
  final gs = await _gruposAtuais(ref, secao);
  if (gs.any((g) => g.nome.toLowerCase() == novo.toLowerCase())) {
    if (context.mounted) _aviso(context, 'Já existe o grupo "$nomeNovo".');
    return;
  }
  String troca(String g) => g == caminho ? novo : (g.startsWith('$caminho/') ? '$novo${g.substring(caminho.length)}' : g);
  // grupo que so existia como "pai" de subgrupos: passa a existir com o nome novo
  final lista = gs.map((g) => GrupoMenu(troca(g.nome), g.itens)).toList();
  final erro = await _gravarGrupos(ref, secao, lista);
  if (context.mounted) _aviso(context, erro ?? 'Grupo renomeado.');
}

/// "⋯" do grupo no menu: excluir o grupo e os subgrupos (os itens voltam para "sem grupo").
Future<void> excluirGrupo(BuildContext context, WidgetRef ref, String secao, String caminho) async {
  final nome = caminho.split('/').last;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Excluir o grupo "$nome"?'),
      content: const Text(
          'O grupo e os subgrupos dele saem do menu. Os itens de dentro continuam no site, no fim da lista (sem grupo). Nada é apagado do NAS.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Excluir')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final gs = await _gruposAtuais(ref, secao);
  final erro = await _gravarGrupos(
      ref, secao, gs.where((g) => g.nome != caminho && !g.nome.startsWith('$caminho/')).toList());
  if (context.mounted) _aviso(context, erro ?? 'Grupo "$nome" excluído.');
}

/// "⋯" do item (coleção de PDFs ou biblioteca de videoaulas): escolher outro grupo.
Future<void> mudarDeGrupo(BuildContext context, WidgetRef ref,
    {required String secao, required String chave, required String nome}) async {
  final gs = await _gruposAtuais(ref, secao);
  if (!context.mounted) return;
  // todos os grupos, inclusive os "pais" que so existem pelos subgrupos
  final caminhos = <String>[];
  for (final g in gs) {
    final p = g.nome.split('/');
    for (var i = 1; i <= p.length; i++) {
      final c = p.sublist(0, i).join('/');
      if (!caminhos.contains(c)) caminhos.add(c);
    }
  }
  final atual = gs.firstWhere((g) => g.itens.contains(chave), orElse: () => GrupoMenu('', [])).nome;
  const novoGrupo = '\u0000novo';
  var busca = '';
  final escolha = await showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(builder: (d, setD) => SimpleDialog(
      title: Text('Mudar "$nome" de grupo'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(
                isDense: true, prefixIcon: Icon(Icons.search, size: 18), hintText: 'Pesquisar grupo…'),
            onChanged: (v) => setD(() => busca = _semAcento(v.trim())),
          ),
        ),
        SizedBox(
          width: 420,
          height: 420,
          child: ListView(children: [
            for (final c in caminhos.where((c) => busca.isEmpty || _semAcento(c).contains(busca)))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.only(left: busca.isEmpty ? 16.0 + 18 * (c.split('/').length - 1) : 16, right: 16),
                leading: Icon(c == atual ? Icons.folder : Icons.folder_outlined, size: 20),
                title: Text(busca.isEmpty ? c.split('/').last : c.replaceAll('/', ' › ')),
                selected: c == atual,
                onTap: () => Navigator.pop(d, c),
              ),
            const Divider(),
            ListTile(
                dense: true,
                leading: const Icon(Icons.create_new_folder_outlined, size: 20),
                title: const Text('Novo grupo…'),
                onTap: () => Navigator.pop(d, novoGrupo)),
            ListTile(
                dense: true,
                leading: const Icon(Icons.folder_off_outlined, size: 20),
                title: const Text('Sem grupo'),
                selected: atual.isEmpty,
                onTap: () => Navigator.pop(d, '')),
          ]),
        ),
      ],
    )),
  );
  if (escolha == null || !context.mounted) return;
  var destino = escolha;
  if (escolha == novoGrupo) {
    final t = await _pedirTexto(context, 'Nome do grupo (subgrupo: "Direito/Trabalho")');
    if (t == null || !context.mounted) return;
    destino = _limparCaminho(t);
    if (destino.isEmpty) return;
  }
  if (destino == atual) return;
  for (final g in gs) {
    g.itens.remove(chave);
  }
  if (destino.isNotEmpty) {
    final g = gs.firstWhere((g) => g.nome == destino, orElse: () {
      final n = GrupoMenu(destino, []);
      gs.add(n);
      return n;
    });
    g.itens.add(chave);
  }
  final erro = await _gravarGrupos(ref, secao, gs);
  if (context.mounted) _aviso(context, erro ?? (destino.isEmpty ? '"$nome" ficou sem grupo.' : '"$nome" foi para ${destino.replaceAll('/', ' › ')}.'));
}

/// "⋯" de uma coleção da Biblioteca no menu (so administrador).
List<ItemAction> acoesColecao(BuildContext context, WidgetRef ref, RaizBib r) => [
      ItemActionButton(
        label: const Text('Renomear'),
        icon: const Icon(Icons.edit_outlined),
        action: () async {
          final n = await _pedirTexto(context, 'Nome da coleção no menu', inicial: r.nome);
          if (n == null || n.isEmpty || n == r.nome) return;
          final erro = await _postRaiz(ref, {'acao': 'renomear', 'pasta': r.pasta, 'nome': n});
          if (context.mounted) _aviso(context, erro ?? 'Coleção renomeada.');
        },
      ),
      ItemActionButton(
        label: const Text('Mudar de grupo…'),
        icon: const Icon(Icons.drive_file_move_outline),
        action: () => mudarDeGrupo(context, ref, secao: 'biblioteca', chave: r.pasta, nome: r.nome),
      ),
      ItemActionButton(
        label: const Text('Excluir'),
        icon: const Icon(Icons.delete_outline),
        action: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
              title: Text('Tirar "${r.nome}" da Biblioteca?'),
              content: const Text(
                  'A coleção some do menu e da Biblioteca. A pasta e os PDFs continuam no NAS; dá para adicionar de novo depois.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Excluir')),
              ],
            ),
          );
          if (ok != true) return;
          final erro = await _postRaiz(ref, {'acao': 'remover', 'pasta': r.pasta});
          if (context.mounted) _aviso(context, erro ?? 'Coleção "${r.nome}" tirada da Biblioteca.');
        },
      ),
    ];

/// Janela do administrador: criar, renomear, ordenar e apagar grupos e escolher o grupo de cada item.
Future<void> gerenciarGrupos(BuildContext context, WidgetRef ref,
        {required String secao, required String titulo, required List<(String, String)> itens}) =>
    showDialog(
        context: context, builder: (_) => _GerenciarGrupos(secao: secao, titulo: titulo, itens: itens));

class _GerenciarGrupos extends ConsumerStatefulWidget {
  final String secao, titulo;
  final List<(String, String)> itens; // (chave, nome)
  const _GerenciarGrupos({required this.secao, required this.titulo, required this.itens});
  @override
  ConsumerState<_GerenciarGrupos> createState() => _GerenciarGruposState();
}

class _GerenciarGruposState extends ConsumerState<_GerenciarGrupos> {
  List<String>? grupos; // nomes na ordem
  final Map<String, String> grupoDe = {}; // chave do item -> nome do grupo
  final Map<String, List<String>> ordemOriginal = {}; // mantem a ordem que ja estava gravada
  bool salvando = false;
  String filtro = '';

  @override
  void initState() {
    super.initState();
    ref.read(menuGruposProvider.future).then((s) {
      if (!mounted) return;
      final gs = s[widget.secao] ?? [];
      setState(() {
        grupos = gs.map((g) => g.nome).toList();
        for (final g in gs) {
          ordemOriginal[g.nome] = g.itens;
          for (final i in g.itens) {
            grupoDe[i] = g.nome;
          }
        }
      });
    });
  }

  Future<void> _novoGrupo() async {
    final t = await _pedirTexto(context, 'Nome do grupo (subgrupo: "Direito/Trabalho")');
    final n = t?.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).join('/');
    if (n == null || n.isEmpty) return;
    if (grupos!.any((g) => g.toLowerCase() == n.toLowerCase())) {
      _aviso(context, 'Já existe o grupo "$n".');
      return;
    }
    setState(() => grupos!.add(n));
  }

  Future<void> _renomear(int i) async {
    final antigo = grupos![i];
    final t = await _pedirTexto(context, 'Nome do grupo', inicial: antigo);
    final n = t?.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).join('/');
    if (n == null || n.isEmpty || n == antigo) return;
    // os subgrupos ("Antigo/...") acompanham
    String novo(String g) => g == antigo ? n : (g.startsWith('$antigo/') ? '$n${g.substring(antigo.length)}' : g);
    if (grupos!.any((g) => g != antigo && !g.startsWith('$antigo/') && g.toLowerCase() == n.toLowerCase())) {
      _aviso(context, 'Já existe o grupo "$n".');
      return;
    }
    setState(() {
      for (var j = 0; j < grupos!.length; j++) {
        final g = grupos![j];
        final ng = novo(g);
        if (ng != g) ordemOriginal[ng] = ordemOriginal.remove(g) ?? [];
        grupos![j] = ng;
      }
      grupoDe.updateAll((k, v) => novo(v));
    });
  }

  void _apagar(int i) => setState(() {
        final g = grupos!.removeAt(i);
        grupoDe.removeWhere((k, v) => v == g);
      });

  void _mover(int i, int d) => setState(() {
        final g = grupos!.removeAt(i);
        grupos!.insert(i + d, g);
      });

  Future<void> _salvar() async {
    setState(() => salvando = true);
    final ordemItens = widget.itens.map((e) => e.$1).toList();
    final corpo = grupos!.map((g) {
      final itens = grupoDe.entries.where((e) => e.value == g).map((e) => e.key).toList();
      final antes = ordemOriginal[g] ?? [];
      // quem ja estava no grupo mantem a posicao; os novos entram na ordem do menu
      int pos(String k) {
        final a = antes.indexOf(k);
        return a >= 0 ? a : 100000 + ordemItens.indexOf(k);
      }

      itens.sort((a, b) => pos(a).compareTo(pos(b)));
      return GrupoMenu(g, itens).toJson();
    }).toList();
    final token = ref.read(userProvider)?.credentials.token ?? '';
    String? erro;
    try {
      final r = await http.post(Uri.base.resolve('mat/api/menu-grupos'),
          headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
          body: jsonEncode({'secao': widget.secao, 'grupos': corpo}));
      if (r.statusCode != 200) {
        try {
          erro = jsonDecode(utf8.decode(r.bodyBytes))['erro']?.toString();
        } catch (_) {
          erro = 'Erro ${r.statusCode}';
        }
      }
    } catch (e) {
      erro = 'Não foi possível gravar: $e';
    }
    ref.invalidate(menuGruposProvider);
    if (!mounted) return;
    setState(() => salvando = false);
    if (erro != null) {
      _aviso(context, erro);
      return;
    }
    Navigator.pop(context);
    _aviso(context, 'Grupos gravados.');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final gs = grupos;
    final itens = widget.itens
        .where((e) => filtro.isEmpty || e.$2.toLowerCase().contains(filtro.toLowerCase()))
        .toList();
    return AlertDialog(
      title: Text('Grupos – ${widget.titulo}'),
      content: SizedBox(
        width: 640,
        height: 520,
        child: gs == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Text('Grupos', style: Theme.of(context).textTheme.titleSmall),
                    const Spacer(),
                    TextButton.icon(
                        onPressed: _novoGrupo,
                        icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                        label: const Text('Novo grupo')),
                  ]),
                  if (gs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                          'Nenhum grupo ainda. Crie um grupo (ex.: Direito, Contabilidade) e escolha abaixo o grupo de cada item. '
                          'Para subgrupo, use barra no nome: "Direito/Trabalho".',
                          style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 170),
                      child: ListView(shrinkWrap: true, children: [
                        for (var i = 0; i < gs.length; i++)
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: const Icon(Icons.folder_outlined, size: 20),
                            title: Text(gs[i]),
                            subtitle: Text('${grupoDe.values.where((v) => v == gs[i]).length} item(ns)'),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(
                                  tooltip: 'Subir',
                                  icon: const Icon(Icons.arrow_upward, size: 18),
                                  onPressed: i == 0 ? null : () => _mover(i, -1)),
                              IconButton(
                                  tooltip: 'Descer',
                                  icon: const Icon(Icons.arrow_downward, size: 18),
                                  onPressed: i == gs.length - 1 ? null : () => _mover(i, 1)),
                              IconButton(
                                  tooltip: 'Renomear',
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  onPressed: () => _renomear(i)),
                              IconButton(
                                  tooltip: 'Apagar o grupo (os itens voltam para "Sem grupo")',
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  onPressed: () => _apagar(i)),
                            ]),
                          ),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [
                    Text('Classificação', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                            isDense: true, prefixIcon: Icon(Icons.search, size: 18), hintText: 'Filtrar itens…'),
                        onChanged: (v) => setState(() => filtro = v.trim()),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView(children: [
                      for (final e in itens)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            Expanded(child: Text(e.$2, overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            DropdownButton<String>(
                              value: gs.contains(grupoDe[e.$1]) ? grupoDe[e.$1] : '',
                              isDense: true,
                              items: [
                                DropdownMenuItem(
                                    value: '', child: Text('Sem grupo', style: TextStyle(color: cs.onSurfaceVariant))),
                                ...gs.map((g) => DropdownMenuItem(value: g, child: Text(g))),
                              ],
                              onChanged: gs.isEmpty
                                  ? null
                                  : (v) => setState(() {
                                        if (v == null || v.isEmpty) {
                                          grupoDe.remove(e.$1);
                                        } else {
                                          grupoDe[e.$1] = v;
                                        }
                                      }),
                            ),
                          ]),
                        ),
                    ]),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
            onPressed: gs == null || salvando ? null : _salvar,
            child: Text(salvando ? 'Gravando…' : 'Gravar')),
      ],
    );
  }
}

// ---- pesquisa na Biblioteca pelo NOME do arquivo, grupo e colecao (indice no servidor; nao le o PDF) ----
class AchadoPdf {
  final Material_ m;
  final String colecao, pasta;
  AchadoPdf(this.m, this.colecao, this.pasta);
}

class BuscaPdf {
  final List<AchadoPdf> resultados;
  final int total;
  BuscaPdf(this.resultados, this.total);
}

final buscaPdfProvider = FutureProvider.autoDispose.family<BuscaPdf, String>((ref, q) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.get(Uri.base.resolve('mat/api/buscar?q=${Uri.encodeQueryComponent(q)}'),
      headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) throw 'Erro ${r.statusCode}';
  final j = jsonDecode(utf8.decode(r.bodyBytes));
  final res = ((j['resultados'] as List?) ?? [])
      .map((e) => AchadoPdf(Material_.fromJson(e), (e['colecao'] ?? '').toString(), (e['pasta'] ?? '').toString()))
      .toList();
  return BuscaPdf(res, (j['total'] as num?)?.toInt() ?? res.length);
});

/// Secao "Encontrado na Biblioteca": PDFs cujo nome, grupo ou colecao tem o que foi digitado.
List<Widget> secaoBuscaPdf(BuildContext context, WidgetRef ref, String q) {
  final cs = Theme.of(context).colorScheme;
  final busca = ref.watch(buscaPdfProvider(q));
  final b = busca.value;
  return [
    Row(children: [
      Icon(Icons.manage_search, size: 22, color: cs.primary),
      const SizedBox(width: 6),
      Text('Encontrado na Biblioteca', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: cs.primary)),
      const SizedBox(width: 10),
      if (b != null && b.total > 0)
        Text(b.total > b.resultados.length ? '${b.total} PDFs (mostrando ${b.resultados.length})' : '${b.total} PDFs',
            style: TextStyle(color: cs.onSurfaceVariant)),
    ]),
    const SizedBox(height: 12),
    ...busca.when(
      loading: () => [const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())],
      error: (e, _) => [Text('Não foi possível pesquisar: $e')],
      data: (b) => b.resultados.isEmpty
          ? [Text('Nenhum PDF com "$q" no nome, no grupo ou na coleção.', style: TextStyle(color: cs.onSurfaceVariant))]
          : [
              Wrap(
                spacing: 14,
                runSpacing: 16,
                children: b.resultados
                    .map((r) => SizedBox(
                          width: 170,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            MaterialCard(r.m),
                            Text([r.colecao, r.pasta].where((e) => e.isNotEmpty).join('  ›  '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                          ]),
                        ))
                    .toList(),
              ),
            ],
    ),
    const Divider(height: 32),
  ];
}

// ---- pesquisa indexada: videoaulas (indice no servidor) + texto dos PDFs ----

/// Texto pesquisado no conteudo dos PDFs da Biblioteca (comum entre a tela e o menu lateral).
final bibliotecaBuscaProvider = StateProvider<String>((ref) => '');

class VideoAchado {
  final String id, tipo, nome, biblioteca, curso, aula, pasta;
  final int duracao;
  VideoAchado.fromJson(Map<String, dynamic> j)
      : id = j['id'].toString(),
        tipo = (j['tipo'] ?? '').toString(),
        nome = nomeAula((j['nome'] ?? '').toString()),
        biblioteca = (j['biblioteca'] ?? '').toString(),
        curso = (j['curso'] ?? '').toString(),
        aula = (j['aula'] ?? '').toString(),
        pasta = (j['pasta'] ?? '').toString(),
        duracao = (j['duracao'] as num?)?.toInt() ?? 0;
}

final buscaVideosProvider = FutureProvider.autoDispose.family<List<VideoAchado>, String>((ref, q) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  final r = await http.get(Uri.base.resolve('mat/api/buscar-videos?q=${Uri.encodeQueryComponent(q)}'),
      headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) throw 'Erro ${r.statusCode}';
  return ((jsonDecode(utf8.decode(r.bodyBytes))['resultados'] as List?) ?? [])
      .map((e) => VideoAchado.fromJson(e))
      .toList();
});

String _duracaoTxt(int s) {
  if (s <= 0) return '';
  final h = s ~/ 3600, m = (s % 3600) ~/ 60;
  return h > 0 ? '${h}h ${m.toString().padLeft(2, '0')}min' : '$m min';
}

/// Abre a tela de resultados da pesquisa nas videoaulas.
/// [abrirItem] recebe o id da aula escolhida (o menu lateral usa o roteador do app para abrir os detalhes).
String _ultimaBuscaVideos = '';

/// Busca do topo, do celular e do teclado: videoaulas e PDFs numa tela so.
void abrirBuscaGeral(BuildContext context) {
  final router = context.router;
  abrirBuscaVideos(context, '', (id) => router.push(DetailsRoute(id: id)));
}

void abrirBuscaVideos(BuildContext context, String q, void Function(String id) abrirItem) {
  // voltando da aula, a busca (sem texto novo) reabre com a ultima pesquisa e os resultados
  final texto = q.isEmpty ? _ultimaBuscaVideos : q;
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => BuscaVideosScreen(inicial: texto, abrirItem: abrirItem)));
}

class BuscaVideosScreen extends ConsumerStatefulWidget {
  final String inicial;
  final void Function(String id) abrirItem;
  const BuscaVideosScreen({required this.inicial, required this.abrirItem, super.key});
  @override
  ConsumerState<BuscaVideosScreen> createState() => _BuscaVideosScreenState();
}

class _BuscaVideosScreenState extends ConsumerState<BuscaVideosScreen> {
  late final TextEditingController c = TextEditingController(text: widget.inicial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.inicial.length); // digitar troca a pesquisa anterior
  late String q = widget.inicial.trim();
  Timer? _espera;

  @override
  void dispose() {
    _espera?.cancel();
    c.dispose();
    super.dispose();
  }

  Widget _cartao(VideoAchado v) {
    final cs = Theme.of(context).colorScheme;
    final img = Uri.base.resolve('jf/Items/${v.id}/Images/Primary?fillWidth=480&quality=85').toString();
    final local = [v.curso, v.aula].where((e) => e.isNotEmpty).join('  ›  ');
    return SizedBox(
      width: 280,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          _ultimaBuscaVideos = q;
          Navigator.of(context).pop();
          widget.abrirItem(v.id);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(fit: StackFit.expand, children: [
                  Container(color: const Color(0xFF1F2326)),
                  Image.network(img,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Icon(Icons.play_circle_outline, size: 42, color: cs.onSurfaceVariant)),
                  if (v.duracao > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(4)),
                        child: Text(_duracaoTxt(v.duracao), style: const TextStyle(fontSize: 11, color: Colors.white)),
                      ),
                    ),
                ]),
              ),
            ),
            Text(v.nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
            Text(v.biblioteca + (local.isNotEmpty ? '  ·  $local' : ''),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final videos = q.length >= 2 ? ref.watch(buscaVideosProvider(q)) : const AsyncValue<List<VideoAchado>>.data([]);
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: const Color(0xFF141618),
        titleSpacing: 0,
        title: SizedBox(
          height: 40,
          child: TextField(
            controller: c,
            autofocus: true,
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              hintText: 'Pesquisar nas videoaulas e nos PDFs…',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerHigh,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              suffixIcon: IconButton(
                tooltip: 'Limpar',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  c.clear();
                  _ultimaBuscaVideos = '';
                  setState(() => q = '');
                },
              ),
            ),
            onChanged: (v) {
              _espera?.cancel();
              _espera = Timer(const Duration(milliseconds: 400), () {
                if (mounted) setState(() => q = v.trim());
              });
            },
            onSubmitted: (v) => setState(() => q = v.trim()),
          ),
        ),
        actions: const [SizedBox(width: 16)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
        children: [
          Row(children: [
            Icon(Icons.ondemand_video, size: 22, color: cs.primary),
            const SizedBox(width: 6),
            Text('Videoaulas', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: cs.primary)),
            const SizedBox(width: 8),
            if (videos.value != null && q.length >= 2)
              Text('${videos.value!.length}${videos.value!.length >= 60 ? '+' : ''} encontradas',
                  style: TextStyle(color: cs.onSurfaceVariant)),
          ]),
          const SizedBox(height: 12),
          ...videos.when(
            loading: () => [const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())],
            error: (e, _) => [Text('Não foi possível pesquisar: $e')],
            data: (l) => q.length < 2
                ? [Text('Digite o que procura: nome da aula, curso, módulo ou assunto.', style: TextStyle(color: cs.onSurfaceVariant))]
                : l.isEmpty
                    ? [Text('Nenhuma videoaula com "$q".', style: TextStyle(color: cs.onSurfaceVariant))]
                    : [Wrap(spacing: 16, runSpacing: 20, children: l.map(_cartao).toList())],
          ),
          const SizedBox(height: 28),
          if (q.length >= 3) ...secaoBuscaPdf(context, ref, q),
        ],
      ),
    );
  }
}

/// Caixa "Pesquisar nos PDFs…" do grupo Biblioteca no menu lateral: busca indexada no texto dos PDFs.
class CampoBuscaBiblioteca extends ConsumerStatefulWidget {
  final VoidCallback abrirBiblioteca;
  const CampoBuscaBiblioteca({required this.abrirBiblioteca, super.key});
  @override
  ConsumerState<CampoBuscaBiblioteca> createState() => _CampoBuscaBibliotecaState();
}

class _CampoBuscaBibliotecaState extends ConsumerState<CampoBuscaBiblioteca> {
  final c = TextEditingController();
  Timer? _espera;

  @override
  void dispose() {
    _espera?.cancel();
    c.dispose();
    super.dispose();
  }

  void _pesquisar(String v, {bool abrir = false}) {
    final q = v.trim();
    ref.read(bibliotecaBuscaProvider.notifier).state = q.length >= 2 ? q : '';
    if (abrir && q.length >= 2) widget.abrirBiblioteca();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bibliotecaBuscaProvider, (_, v) {
      if (v.isEmpty && c.text.isNotEmpty) c.clear();
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 4, 6),
      child: TextField(
        controller: c,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Pesquisar na Biblioteca…',
          hintStyle: const TextStyle(fontSize: 13),
          prefixIcon: const Icon(Icons.manage_search, size: 18),
          isDense: true,
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
        ),
        onChanged: (v) {
          _espera?.cancel();
          _espera = Timer(const Duration(milliseconds: 600), () => _pesquisar(v, abrir: true));
        },
        onSubmitted: (v) => _pesquisar(v, abrir: true),
      ),
    );
  }
}

class _MateriaisScreenState extends ConsumerState<MateriaisScreen> {
  static const _favoritos = bibliotecaFavoritos;
  static const _excluidos = '__excluidos__';
  String filtro = '';
  // busca no texto dos PDFs: espera parar de digitar (400 ms) e pelo menos 3 letras
  Timer? _espera;
  late final TextEditingController _campo = TextEditingController(text: ref.read(bibliotecaBuscaProvider));

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _campo.dispose();
    super.dispose();
  }

  bool _passa(Material_ m, String grupo) =>
      filtro.isEmpty || m.nome.toLowerCase().contains(filtro) || grupo.toLowerCase().contains(filtro);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final admin = ref.watch(userProvider)?.policy?.isAdministrator == true;
    final listaRaizes = ref.watch(raizesProvider).value;
    var raiz = ref.watch(bibliotecaRaizProvider);
    // colecao que saiu da Biblioteca (ou o padrao antigo 'OAB'): abre a primeira da lista
    if (listaRaizes != null &&
        listaRaizes.isNotEmpty &&
        raiz != _favoritos &&
        raiz != _excluidos &&
        !listaRaizes.any((r) => r.pasta == raiz)) {
      raiz = listaRaizes.first.pasta;
    }
    final buscaTexto = ref.watch(bibliotecaBuscaProvider);
    // pesquisa feita pela caixa do menu lateral: mostra o texto aqui tambem
    ref.listen(bibliotecaBuscaProvider, (_, v) {
      if (v != _campo.text.trim() && (v.isNotEmpty || _campo.text.trim().length >= 2)) {
        _campo.text = v;
      }
    });
    final raizes = listaRaizes ?? bibliotecaRaizes.map((r) => RaizBib(r, r)).toList();
    final nomeRaiz = raizes.firstWhere((r) => r.pasta == raiz, orElse: () => RaizBib(raiz, raiz)).nome;
    final temas = ref.watch(temasProvider).value ?? [];
    final verFavoritos = raiz == _favoritos;
    final meus = ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio;
    final verExcluidos = raiz == _excluidos;
    final dados = verFavoritos
        ? AsyncValue<Map<String, List<Material_>>>.data({'Favoritos': meus.favoritos})
        : verExcluidos
            ? ref.watch(ocultosProvider)
            : ref.watch(avulsosProvider(raiz));

    Widget cartao(Material_ m, {Tema? tema, String grupo = ''}) => Stack(
          children: [
            MaterialCard(m),
            if (admin)
              Positioned(
                right: 0,
                top: 0,
                child: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 18, color: Colors.white),
                  tooltip: 'Opções',
                  onSelected: (v) async {
                    if (v == 'add') await _adicionarAoTema(context, ref, m);
                    if (v == 'rcl' && context.mounted) await _reclassificar(context, ref, m, raiz, grupo);
                    if (v == 'orig') {
                      final erro = await _postReclass(ref, {'url': m.url, 'desfazer': true});
                      if (context.mounted) _aviso(context, erro ?? 'Voltou para a pasta original.');
                    }
                    if (v == 'rem' && tema != null) await _postTema(ref, {'acao': 'remover', 'id': tema.id, 'url': m.url});
                    if (v == 'exc' && context.mounted) await _ocultar(context, ref, m);
                    if (v == 'res' && context.mounted) await _ocultar(context, ref, m, mostrar: true);
                  },
                  itemBuilder: (_) => verExcluidos
                      ? const [
                          PopupMenuItem(
                              value: 'res',
                              child: ListTile(
                                  dense: true, leading: Icon(Icons.restore), title: Text('Restaurar na biblioteca'))),
                        ]
                      : [
                          const PopupMenuItem(value: 'add', child: Text('Adicionar ao tema…')),
                          if (tema == null && !verFavoritos)
                            const PopupMenuItem(
                                value: 'rcl',
                                child: ListTile(
                                    dense: true,
                                    leading: Icon(Icons.drive_file_move_outline),
                                    title: Text('Reclassificar…'),
                                    subtitle: Text('Outra coleção ou grupo'))),
                          if (m.reclassificado && tema == null)
                            const PopupMenuItem(value: 'orig', child: Text('Voltar para a pasta original')),
                          if (tema != null) const PopupMenuItem(value: 'rem', child: Text('Tirar deste tema')),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                              value: 'exc',
                              child: ListTile(
                                  dense: true,
                                  leading: Icon(Icons.delete_outline),
                                  title: Text('Excluir da biblioteca'),
                                  subtitle: Text('Não apaga do NAS'))),
                        ],
                ),
              ),
          ],
        );

    final corpo = LayoutBuilder(builder: (context, cons) {
    // largura util da lista (para colocar grupos pequenos lado a lado)
    final larguraUtil = cons.maxWidth - 48;
    // videoaulas.online: no celular o titulo, a pesquisa e o botao ficam um embaixo do outro
    final estreita = cons.maxWidth < 600;
    final margem = estreita ? 16.0 : 24.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(margem, 16, margem, estreita ? 120 : 48), // celular: acima da barra de baixo
      children: [
        Flex(
          direction: estreita ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: estreita ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
          spacing: estreita ? 10 : 0,
          children: [
            // no celular esta tela nao tinha o botao do menu, como as outras
            if (estreita && (Scaffold.maybeOf(context)?.hasDrawer ?? false))
              Row(
                spacing: 12,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Menu',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    icon: const Icon(Icons.menu_rounded),
                  ),
                  Expanded(child: Text('Biblioteca de PDFs', style: Theme.of(context).textTheme.headlineSmall)),
                  IconButton.filledTonal(
                    tooltip: 'Buscar no portal',
                    onPressed: () => abrirBuscaGeral(context),
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              )
            else
              Text('Biblioteca de PDFs', style: Theme.of(context).textTheme.headlineSmall),
            if (!estreita) const Spacer(),
            SizedBox(
              width: estreita ? double.infinity : 300,
              child: TextField(
                controller: _campo,
                decoration: const InputDecoration(
                  hintText: 'Pesquisar por nome, grupo ou coleção…',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
                ),
                onChanged: (v) {
                  _espera?.cancel();
                  _espera = Timer(const Duration(milliseconds: 400), () {
                    if (mounted) ref.read(bibliotecaBuscaProvider.notifier).state = v.trim().length >= 2 ? v.trim() : '';
                  });
                },
              ),
            ),
            if (admin) ...[
              if (!estreita) const SizedBox(width: 12),
              Align(
               alignment: Alignment.centerLeft,
               child: FilledButton.icon(
                onPressed: () async {
                  final nome = await _pedirTexto(context, 'Nome do novo tema');
                  if (nome != null && nome.isNotEmpty) await _postTema(ref, {'acao': 'criar', 'nome': nome});
                },
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: const Text('Novo tema'),
               ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text('PDFs e materiais que não estão ligados a uma videoaula. Clique para ler aqui mesmo.',
            style: TextStyle(color: cs.onSurfaceVariant)),
        const SizedBox(height: 20),
        // videoaulas.online: destaque do ultimo PDF lido nesta colecao (o mesmo das colecoes de video)
        if (buscaTexto.isEmpty && !verFavoritos && !verExcluidos)
          _DestaqueLeitura(raiz: raiz, colecao: dados.value ?? const {}),
        if (buscaTexto.isNotEmpty) ...secaoBuscaPdf(context, ref, buscaTexto),
        // temas
        if (buscaTexto.isEmpty && temas.isNotEmpty) ...[
          Text('Temas', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: cs.primary)),
          const SizedBox(height: 12),
          ...temas.map((t) {
            final itens = t.arquivos.where((m) => _passa(m, t.nome)).toList();
            return Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Row(children: [
                    Icon(Icons.bookmark_outline, size: 20, color: cs.primary),
                    const SizedBox(width: 6),
                    Text('${t.nome} (${t.arquivos.length})', style: Theme.of(context).textTheme.titleMedium),
                    if (admin)
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_horiz, size: 18),
                        onSelected: (v) async {
                          if (v == 'ren') {
                            final n = await _pedirTexto(context, 'Renomear tema', inicial: t.nome);
                            if (n != null && n.isNotEmpty) await _postTema(ref, {'acao': 'renomear', 'id': t.id, 'nome': n});
                          }
                          if (v == 'exc') await _postTema(ref, {'acao': 'excluir', 'id': t.id});
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'ren', child: Text('Renomear')),
                          PopupMenuItem(value: 'exc', child: Text('Excluir tema (os PDFs continuam no NAS)')),
                        ],
                      ),
                  ]),
                  if (itens.isEmpty)
                    Text('Tema vazio — use ⋮ › "Adicionar ao tema…" em qualquer PDF abaixo.',
                        style: TextStyle(color: cs.onSurfaceVariant))
                  else
                    Wrap(spacing: 14, runSpacing: 16, children: itens.map((m) => cartao(m, tema: t)).toList()),
                ],
              ),
            );
          }),
          const Divider(height: 32),
        ],
        if (buscaTexto.isEmpty) ...[
        // as colecoes ficam no menu lateral (grupo Biblioteca); aqui so o nome da aberta
        Row(children: [
          Icon(verFavoritos ? Icons.star : Icons.folder, size: 22, color: cs.primary),
          const SizedBox(width: 8),
          Text(verFavoritos ? 'Favoritos (${meus.favoritos.length})' : nomeRaiz,
              style: Theme.of(context).textTheme.titleLarge),
        ]),
        const SizedBox(height: 20),
        // cada grupo e um item proprio da lista: so os grupos visiveis sao montados
        // (antes os ~1.000 cartoes e todas as capas eram pedidos de uma vez)
        ...dados.when(
          loading: () => [const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))],
          error: (e, _) => [Text('Não foi possível carregar: $e')],
          data: (g) {
            final grupos = g.map((k, v) => MapEntry(k, v.where((m) => _passa(m, k)).toList()))
              ..removeWhere((k, v) => v.isEmpty);
            if (grupos.isEmpty) {
              return [Text(verFavoritos
                  ? 'Nenhum favorito ainda. Clique no coração ♡ de qualquer PDF para guardar aqui.'
                  : verExcluidos
                      ? 'Nenhum material excluído.'
                      : 'Nenhum material avulso nesta pasta.')];
            }
            // videoaulas.online: grupos pequenos ficam lado a lado quando cabem na largura; cada LINHA e um
            // item da lista (continua montando so o que esta visivel)
            const cw = 144.0, gap = 32.0; // cartao 130 + espaco 14; distancia entre grupos
            Widget bloco(MapEntry<String, List<Material_>> e, double? w) => SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Row(children: [
                        Icon(Icons.folder_outlined, size: 20, color: cs.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Flexible(
                          child: TextoComDica((e.key.isEmpty ? nomeRaiz : e.key).replaceAll('/', '  ›  '),
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                      ]),
                      Wrap(spacing: 14, runSpacing: 16, children: e.value.map((m) => cartao(m, grupo: e.key)).toList()),
                    ],
                  ),
                );
            final linhas = <Widget>[];
            var atual = <Widget>[];
            var usado = 0.0;
            void fecha() {
              if (atual.isEmpty) return;
              linhas.add(Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: atual),
              ));
              atual = [];
              usado = 0;
            }

            for (final e in grupos.entries) {
              // largura do bloco = seus cartoes (no minimo 2, para o titulo caber)
              final w = (e.value.length < 2 ? 2 : e.value.length) * cw - 14;
              if (w >= larguraUtil) {
                fecha();
                linhas.add(Padding(padding: const EdgeInsets.only(bottom: 22), child: bloco(e, null)));
                continue;
              }
              if (usado > 0 && usado + gap + w > larguraUtil) fecha();
              if (usado > 0) atual.add(const SizedBox(width: gap));
              atual.add(bloco(e, w));
              usado += (usado > 0 ? gap : 0) + w;
            }
            fecha();
            return linhas;
          },
        ),
        ],
      ],
    );
    });

    if (widget.embutida) {
      return Padding(
        padding: EdgeInsetsDirectional.only(start: AdaptiveLayout.of(context).sideBarWidth),
        child: Material(color: cs.surface, child: corpo),
      );
    }
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(backgroundColor: const Color(0xFF141618), title: const Text('Materiais')),
      body: corpo,
    );
  }
}

/// Leitor integrado: o PDF abre numa janela dentro do portal (visualizador do navegador num iframe).
/// [pagina] e [busca]: abre direto na pagina achada pela pesquisa, com o termo marcado.
void abrirMaterial(Material_ m, [BuildContext? context, WidgetRef? ref, int? pagina, String? busca]) {
  final url = Uri.base.resolve(m.url).toString();
  // registra para o "Continuar lendo" do dashboard
  if (ref != null && m.tipo == 'pdf') meusMateriaisAcao(ref, 'lido', m);
  if (context == null || m.tipo != 'pdf') {
    ul.launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
    return;
  }
  // sem pagina pedida: abre onde o usuario parou (vale em qualquer aparelho; o PDF.js so lembra no navegador)
  final guardada = ref?.read(paginasLidasProvider)[m.rel] ?? m.pagina;
  if (pagina == null && guardada > 1) pagina = guardada;
  if (ref != null && m.tipo == 'pdf') _marcarLeitura(ref, m, guardada);
  // o leitor (web/pdf/web/videoaulas.js) avisa a pagina atual: guarda para o "Continuar lendo"
  Future<void> ultimaGravacao = Future.value();
  int? ultimaPagina, totalPaginas;
  void aoMensagem(web.Event e) {
    final d = (e as web.MessageEvent).data.dartify();
    if (ref == null || d is! Map || d['tipo'] != 'va-pagina') return;
    final pg = (d['pagina'] as num?)?.toInt() ?? 0;
    if (pg > 0) ultimaPagina = pg;
    totalPaginas = (d['paginas'] as num?)?.toInt() ?? totalPaginas;
    final token = ref.read(userProvider)?.credentials.token ?? '';
    ultimaGravacao = http.post(Uri.base.resolve('mat/api/meus'),
        headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
        body: jsonEncode({'acao': 'pagina', 'url': m.url, 'pagina': d['pagina'], 'paginas': d['paginas']}));
  }

  final ouvinte = aoMensagem.toJS;
  web.window.addEventListener('message', ouvinte);
  final viewId = 'pdf-${DateTime.now().microsecondsSinceEpoch}';
  ui_web.platformViewRegistry.registerViewFactory(viewId, (int _) {
    // leitor PDF.js (o mesmo do Firefox) hospedado no site em web/pdf/, nas cores do portal;
    // abre com 80% da largura da tela e volta onde parou (historico do proprio PDF.js)
    final f = web.HTMLIFrameElement()
      ..src = '/pdf/web/viewer.html?file=${Uri.encodeComponent(m.url)}'
          '${pagina != null ? '#page=$pagina${busca != null ? '&search=${Uri.encodeComponent(busca)}' : ''}' : ''}'
      ..allow = 'fullscreen'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%';
    return f;
  });
  showDialog(
    context: context,
    builder: (c) => Dialog.fullscreen(
      backgroundColor: const Color(0xFF141618),
      child: Column(
        children: [
          Material(
            color: const Color(0xFF141618),
            child: Row(
              children: [
                SizedBox(width: MediaQuery.sizeOf(c).width < 600 ? 0 : 8),
                IconButton(icon: const Icon(Icons.close), tooltip: 'Fechar', onPressed: () => Navigator.pop(c)),
                const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFE5534B)),
                const SizedBox(width: 8),
                Expanded(child: Text(m.nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16))),
                // celular: so o icone (o texto tomava o lugar do nome do PDF)
                if (MediaQuery.sizeOf(c).width < 600)
                  IconButton(
                    tooltip: 'Abrir em nova aba / baixar',
                    onPressed: () => ul.launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
                    icon: const Icon(Icons.open_in_new, size: 20),
                  )
                else
                  TextButton.icon(
                    onPressed: () => ul.launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Abrir em nova aba / baixar'),
                  ),
                const SizedBox(width: 12),
              ],
            ),
          ),
          Expanded(child: HtmlElementView(viewType: viewId)),
        ],
      ),
    ),
  ).then((_) async {
    // na hora: o cartao do "Continuar lendo" ja mostra a pagina onde parou
    if (ref != null && ultimaPagina != null) {
      _marcarLeitura(ref, m, ultimaPagina!);
      // e o servidor gera a capa dessa pagina so agora, uma vez (nao a cada pagina virada)
      final token = ref.read(userProvider)?.credentials.token ?? '';
      ultimaGravacao = http.post(Uri.base.resolve('mat/api/meus'),
          headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
          body: jsonEncode({'acao': 'pagina', 'url': m.url, 'pagina': ultimaPagina, 'paginas': totalPaginas ?? 0, 'fechou': true}));
    }
    // ao fechar, o leitor ainda manda a pagina atual: espera chegar e ser gravada antes de atualizar
    // o "Continuar lendo" (antes atualizava cedo demais e o cartao ficava com a pagina antiga)
    await Future.delayed(const Duration(milliseconds: 600));
    web.window.removeEventListener('message', ouvinte);
    try {
      await ultimaGravacao;
    } catch (_) {}
    if (ref != null && context.mounted) ref.invalidate(meusMateriaisProvider);
  });
}

/// Botao "Materiais (n)" para o topo do modulo/curso: abre os materiais para ler ou baixar.
class BotaoMateriais extends ConsumerWidget {
  final String itemId;
  final bool compacto; // so o icone com a quantidade (topo do curso no celular)
  const BotaoMateriais({required this.itemId, this.compacto = false, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(materiaisDoItemProvider(itemId)).value ?? {};
    if (g.isEmpty) return const SizedBox.shrink();
    final total = g.values.fold<int>(0, (a, b) => a + b.length);
    void abrir() => showDialog(
        context: context,
        builder: (c) => Dialog(
          insetPadding: EdgeInsets.all(compacto ? 12 : 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 700),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.library_books_outlined),
                  title: Text('Materiais ($total)'),
                  subtitle: const Text('Clique para ler (PDF) ou baixar'),
                  trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c)),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: g.entries.map((e) => _grupo(c, e.key, e.value)).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    if (compacto) {
      return IconButton(
        tooltip: 'Materiais ($total)',
        onPressed: abrir,
        icon: Badge(label: Text('$total'), child: const Icon(Icons.library_books_outlined)),
      );
    }
    return FilledButton.tonalIcon(
      onPressed: abrir,
      icon: const Icon(Icons.library_books_outlined, size: 18),
      label: Text('Materiais ($total)'),
    );
  }
}

/// Dialogo "Nova biblioteca": escolhe a pasta do NAS, o nome e o tipo (so administrador).
Future<void> novaBiblioteca(BuildContext context, WidgetRef ref, {VoidCallback? aoCriar}) async {
  await showDialog(context: context, builder: (c) => _NovaBiblioteca(aoCriar: aoCriar));
}

class _NovaBiblioteca extends ConsumerStatefulWidget {
  final VoidCallback? aoCriar;
  const _NovaBiblioteca({this.aoCriar});
  @override
  ConsumerState<_NovaBiblioteca> createState() => _NovaBibliotecaState();
}

class _NovaBibliotecaState extends ConsumerState<_NovaBiblioteca> {
  String rel = '';
  List<String> pastas = [];
  bool carregando = true;
  String tipo = 'tvshows';
  final nome = TextEditingController();
  String? erro;
  bool salvando = false;

  Map<String, String> get _h => {'Authorization': 'MediaBrowser Token="${ref.read(userProvider)?.credentials.token ?? ''}"'};

  @override
  void initState() {
    super.initState();
    _abrir('');
  }

  Future<void> _abrir(String r) async {
    setState(() => carregando = true);
    final resp = await http.get(Uri.base.resolve('mat/api/pastas?rel=${Uri.encodeQueryComponent(r)}'), headers: _h);
    final j = jsonDecode(utf8.decode(resp.bodyBytes));
    setState(() {
      rel = r;
      pastas = ((j['pastas'] as List?) ?? []).cast<String>();
      carregando = false;
      if (r.isNotEmpty) nome.text = r.split('/').last;
    });
  }

  Future<void> _criar() async {
    setState(() {
      salvando = true;
      erro = null;
    });
    final resp = await http.post(Uri.base.resolve('mat/api/criar-biblioteca'),
        headers: {..._h, 'Content-Type': 'application/json'},
        body: jsonEncode({'nome': nome.text.trim(), 'rel': rel, 'tipo': tipo}));
    final j = jsonDecode(utf8.decode(resp.bodyBytes));
    if (!mounted) return;
    if (resp.statusCode == 200) {
      Navigator.pop(context);
      widget.aoCriar?.call();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Biblioteca "${j['nome']}" criada. As aulas aparecem em alguns minutos.')));
    } else {
      setState(() {
        salvando = false;
        erro = j['erro']?.toString() ?? 'Erro ${resp.statusCode}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final partes = rel.isEmpty ? <String>[] : rel.split('/');
    return AlertDialog(
      title: const Text('Nova biblioteca'),
      content: SizedBox(
        width: 560,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('1. Escolha a pasta do NAS (MyVideos):', style: TextStyle(color: cs.onSurfaceVariant)),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(onPressed: () => _abrir(''), child: const Text('MyVideos')),
                for (var i = 0; i < partes.length; i++) ...[
                  const Icon(Icons.chevron_right, size: 16),
                  TextButton(onPressed: () => _abrir(partes.sublist(0, i + 1).join('/')), child: Text(partes[i])),
                ],
              ],
            ),
            Expanded(
              child: Container(
                decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(6)),
                child: carregando
                    ? const Center(child: CircularProgressIndicator())
                    : pastas.isEmpty
                        ? const Center(child: Text('Sem subpastas aqui.'))
                        : ListView(
                            children: pastas
                                .map((p) => ListTile(
                                      dense: true,
                                      leading: const Icon(Icons.folder_outlined),
                                      title: Text(p),
                                      onTap: () => _abrir(rel.isEmpty ? p : '$rel/$p'),
                                    ))
                                .toList(),
                          ),
              ),
            ),
            Text('2. Nome e tipo:', style: TextStyle(color: cs.onSurfaceVariant)),
            Row(
              spacing: 12,
              children: [
                Expanded(child: TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome da biblioteca', isDense: true))),
                DropdownButton<String>(
                  value: tipo,
                  items: const [
                    DropdownMenuItem(value: 'tvshows', child: Text('Cursos com módulos')),
                    DropdownMenuItem(value: 'movies', child: Text('Lista de aulas')),
                  ],
                  onChanged: (v) => setState(() => tipo = v ?? 'tvshows'),
                ),
              ],
            ),
            if (erro != null) Text(erro!, style: TextStyle(color: cs.error)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: rel.isEmpty || salvando ? null : _criar,
          child: Text(salvando ? 'Criando…' : 'Criar com a pasta "${partes.isEmpty ? '' : partes.last}"'),
        ),
      ],
    );
  }
}


/// videoaulas.online: quadro no topo da colecao com o ultimo PDF lido nela (pagina onde parou + barra de
/// leitura); se nada foi lido ainda, sugere o primeiro PDF da colecao.
class _DestaqueLeitura extends ConsumerWidget {
  final String raiz;
  final Map<String, List<Material_>> colecao;
  const _DestaqueLeitura({required this.raiz, required this.colecao});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final lidos = (ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio).lidos;
    final local = ref.watch(paginasLidasProvider);
    String dec(String r) {
      try {
        return Uri.decodeComponent(r);
      } catch (_) {
        return r;
      }
    }

    bool daColecao(Material_ m) => dec(m.rel).startsWith('$raiz/');
    // o lido agora neste aparelho vem na frente (o mapa local esta na ordem de leitura)
    final ordemLocal = local.keys.toList().reversed.toList();
    final candidatos = [
      for (final r in ordemLocal) ...lidos.where((m) => m.rel == r),
      ...lidos.where((m) => !local.containsKey(m.rel)),
    ];
    var m = candidatos.where((x) => x.tipo == 'pdf' && daColecao(x)).firstOrNull;
    final inicio = m == null;
    m ??= colecao.values.expand((l) => l).where((x) => x.tipo == 'pdf').firstOrNull;
    if (m == null) return const SizedBox.shrink();
    final pg = local[m.rel] ?? m.pagina;
    final prog = !inicio && m.paginas > 0 && pg > 0 ? (pg / m.paginas).clamp(0.0, 1.0).toDouble() : null;
    final item = m;
    // abaixo do destaque: os outros PDFs lidos por ultimo nesta colecao
    final outros = ContinuarLendoRow(
      padding: EdgeInsets.zero,
      rotulo: 'Lidos por último nesta coleção',
      compacto: true,
      inicio: 2, // o 1 e o destaque
      filtro: (x) => x.rel != item.rel && daColecao(x),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _quadro(context, ref, cs, item, inicio, pg, prog),
      outros,
      // videoaulas.online: favoritos so desta colecao/grupo (pedido do usuario em 07/12/2026)
      ContinuarLendoRow(
        padding: EdgeInsets.zero,
        rotulo: 'Favoritos nesta coleção',
        compacto: true,
        favoritos: true,
        filtro: daColecao,
      ),
    ]);
  }

  Widget _quadro(BuildContext context, WidgetRef ref, ColorScheme cs, Material_ item, bool inicio, int pg, double? prog) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: LayoutBuilder(builder: (context, cons) {
          final estreito = cons.maxWidth < 440; // celular: texto e botoes embaixo da capa
          final capa =
          // capa na pagina onde parou (a 1a se ainda nao leu), com o numero 1 como na fileira de baixo
          CartaoNumerado(
            position: 1,
            titulo: item.nome,
            thumbW: 105, // mesmo tamanho dos "Lidos por ultimo" (fileira compacta)
            thumbH: 140,
            rodape: const SizedBox.shrink(), // o nome ja aparece ao lado; sem a faixa sobre a capa
            onTap: () => abrirMaterial(item, context, ref),
            progresso: prog,
            imagem: Stack(fit: StackFit.expand, children: [
              Container(color: cs.surfaceContainerHighest),
              const Center(child: Icon(Icons.picture_as_pdf_outlined, size: 48, color: Color(0xFFE5534B))),
              if (item.miniatura != null) CapaPdf(pg > 1 ? '${item.miniatura!}&p=$pg' : item.miniatura!),
            ]),
          );
          final texto = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (inicio) Text('Comece por aqui', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                Text(item.nome,
                    style: MediaQuery.sizeOf(context).width < 600
                        ? Theme.of(context).textTheme.titleMedium
                        : Theme.of(context).textTheme.titleLarge,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis),
                if (prog != null) ...[
                  Text('Página $pg de ${item.paginas}', style: TextStyle(color: cs.onSurfaceVariant)),
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: LinearProgressIndicator(value: prog, minHeight: 4)),
                ] else
                  Text(item.tamanhoTxt, style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                // Wrap: no celular a estrela desce para a linha de baixo em vez de cortar o botao
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  FilledButton.icon(
                    onPressed: () => abrirMaterial(item, context, ref),
                    icon: const Icon(Icons.menu_book_rounded),
                    label: Text(inicio ? 'Começar a leitura' : 'Continuar lendo'),
                  ),
                  // favoritar (estrela, como nos navegadores)
                  Builder(builder: (_) {
                    final fav = (ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio).favorito(item);
                    return IconButton(
                      tooltip: fav ? 'Tirar dos favoritos' : 'Adicionar aos favoritos',
                      icon: Icon(fav ? Icons.star_rounded : Icons.star_border_rounded,
                          size: 28, color: fav ? cs.primary : cs.onSurfaceVariant),
                      onPressed: () => meusMateriaisAcao(ref, fav ? 'desfavoritar' : 'favoritar', item),
                    );
                  }),
                ]),
              ],
            );
          return estreito
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [capa, texto])
              : Row(children: [capa, const SizedBox(width: 20), Expanded(child: texto)]);
        }),
      ),
    );
  }
}


/// videoaulas.online: menu no celular/toque precisa de linhas mais altas (pedido do usuario em 07/12/2026)
bool menuDeToque(BuildContext context) =>
    AdaptiveLayout.inputDeviceOf(context) == InputDevice.touch || MediaQuery.sizeOf(context).width < 600;

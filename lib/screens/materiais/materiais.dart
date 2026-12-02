// videoaulas.online: MATERIAIS (PDF, PPT, planilhas, Word, ZIP) guardados nas pastas do NAS.
// Servidos pelo servico /mat/ da VPS (videoaulas-materiais.py), so para quem esta logado.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart' as ul;
import 'package:web/web.dart' as web;
import 'dart:ui_web' as ui_web;

import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';

import 'package:fladder/providers/user_provider.dart';

class Material_ {
  final String nome, arquivo, tipo, url;
  final String? miniatura;
  final int tamanho;

  /// onde o usuario parou no leitor (0 = ainda nao leu); so vem no "Continuar lendo"
  final int pagina, paginas;
  Material_.fromJson(Map<String, dynamic> j)
      : nome = j['nome'] ?? '',
        arquivo = j['arquivo'] ?? '',
        tipo = (j['tipo'] ?? '').toString().toLowerCase(),
        url = j['url'] ?? '',
        miniatura = j['miniatura'],
        tamanho = (j['tamanho'] ?? 0) as int,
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

/// Cartao de um material: miniatura da 1a pagina (PDF) ou icone do tipo.
class MaterialCard extends ConsumerStatefulWidget {
  final Material_ m;
  final double largura;
  const MaterialCard(this.m, {this.largura = 170, super.key});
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
                      if (m.miniatura != null)
                        Image.network(Uri.base.resolve(m.miniatura!).toString(),
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            filterQuality: FilterQuality.medium,
                            frameBuilder: (_, child, frame, sincrono) => frame == null && !sincrono
                                ? const SizedBox.shrink()
                                : ColoredBox(color: const Color(0xFF0B0C0E), child: child),
                            errorBuilder: (_, __, ___) => const SizedBox.shrink()),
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
                              icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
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

/// Grupos do menu lateral recolhidos (lembrado neste navegador).
final menuRecolhidoProvider =
    StateProvider.family<bool, String>((ref, k) => web.window.localStorage.getItem('va_rec_$k') == '1');

void alternarMenuRecolhido(WidgetRef ref, String k) {
  final v = !ref.read(menuRecolhidoProvider(k));
  web.window.localStorage.setItem('va_rec_$k', v ? '1' : '0');
  ref.read(menuRecolhidoProvider(k).notifier).state = v;
}

class _MateriaisScreenState extends ConsumerState<MateriaisScreen> {
  static const raizes = bibliotecaRaizes;
  static const _favoritos = bibliotecaFavoritos;
  static const _excluidos = '__excluidos__';
  void _ir(String r) => ref.read(bibliotecaRaizProvider.notifier).state = r;
  String filtro = '';

  bool _passa(Material_ m, String grupo) =>
      filtro.isEmpty || m.nome.toLowerCase().contains(filtro) || grupo.toLowerCase().contains(filtro);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final admin = ref.watch(userProvider)?.policy?.isAdministrator == true;
    final raiz = ref.watch(bibliotecaRaizProvider);
    final temas = ref.watch(temasProvider).value ?? [];
    final verFavoritos = raiz == _favoritos;
    final meus = ref.watch(meusMateriaisProvider).value ?? MeusMateriais.vazio;
    final verExcluidos = raiz == _excluidos;
    final dados = verFavoritos
        ? AsyncValue<Map<String, List<Material_>>>.data({'Favoritos': meus.favoritos})
        : verExcluidos
            ? ref.watch(ocultosProvider)
            : ref.watch(avulsosProvider(raiz));

    Widget cartao(Material_ m, {Tema? tema}) => Stack(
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

    final corpo = ListView(
      padding: EdgeInsets.fromLTRB(widget.embutida ? 24 : 24, 16, 24, 48),
      children: [
        Row(
          children: [
            Text('Biblioteca de PDFs', style: Theme.of(context).textTheme.headlineSmall),
            const Spacer(),
            SizedBox(
              width: 260,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Filtrar por nome…',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
                ),
                onChanged: (v) => setState(() => filtro = v.toLowerCase()),
              ),
            ),
            if (admin) ...[
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: () async {
                  final nome = await _pedirTexto(context, 'Nome do novo tema');
                  if (nome != null && nome.isNotEmpty) await _postTema(ref, {'acao': 'criar', 'nome': nome});
                },
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: const Text('Novo tema'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text('PDFs e materiais que não estão ligados a uma videoaula. Clique para ler aqui mesmo.',
            style: TextStyle(color: cs.onSurfaceVariant)),
        const SizedBox(height: 20),
        // temas
        if (temas.isNotEmpty) ...[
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
        Text('Pastas', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              avatar: Icon(verFavoritos ? Icons.favorite : Icons.favorite_border, size: 16, color: cs.primary),
              showCheckmark: false,
              label: Text('Favoritos (${meus.favoritos.length})'),
              selected: verFavoritos,
              onSelected: (_) => _ir(_favoritos),
            ),
            ...raizes.map(
                (r) => ChoiceChip(label: Text(r), selected: r == raiz, onSelected: (_) => _ir(r))),
          ],
        ),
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
            return grupos.entries
                  .map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            Row(children: [
                              Icon(Icons.folder_outlined, size: 20, color: cs.onSurfaceVariant),
                              const SizedBox(width: 6),
                              Text((e.key.isEmpty ? raiz : e.key).replaceAll('/', '  ›  '),
                                  style: Theme.of(context).textTheme.titleMedium),
                            ]),
                            Wrap(spacing: 14, runSpacing: 16, children: e.value.map((m) => cartao(m)).toList()),
                          ],
                        ),
                      ))
                  .toList();
          },
        ),
      ],
    );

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
void abrirMaterial(Material_ m, [BuildContext? context, WidgetRef? ref]) {
  final url = Uri.base.resolve(m.url).toString();
  // registra para o "Continuar lendo" do dashboard
  if (ref != null && m.tipo == 'pdf') meusMateriaisAcao(ref, 'lido', m);
  if (context == null || m.tipo != 'pdf') {
    ul.launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
    return;
  }
  final viewId = 'pdf-${DateTime.now().microsecondsSinceEpoch}';
  ui_web.platformViewRegistry.registerViewFactory(viewId, (int _) {
    // leitor PDF.js (o mesmo do Firefox) hospedado no site em web/pdf/, nas cores do portal;
    // abre com 80% da largura da tela e volta onde parou (historico do proprio PDF.js)
    final f = web.HTMLIFrameElement()
      ..src = '/pdf/web/viewer.html?file=${Uri.encodeComponent(m.url)}'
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
                const SizedBox(width: 8),
                IconButton(icon: const Icon(Icons.close), tooltip: 'Fechar', onPressed: () => Navigator.pop(c)),
                const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFE5534B)),
                const SizedBox(width: 8),
                Expanded(child: Text(m.nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16))),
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
  );
}

/// Botao "Materiais (n)" para o topo do modulo/curso: abre os materiais para ler ou baixar.
class BotaoMateriais extends ConsumerWidget {
  final String itemId;
  const BotaoMateriais({required this.itemId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(materiaisDoItemProvider(itemId)).value ?? {};
    if (g.isEmpty) return const SizedBox.shrink();
    final total = g.values.fold<int>(0, (a, b) => a + b.length);
    return FilledButton.tonalIcon(
      onPressed: () => showDialog(
        context: context,
        builder: (c) => Dialog(
          insetPadding: const EdgeInsets.all(32),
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
      ),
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

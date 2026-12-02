// videoaulas.online: MATERIAIS (PDF, PPT, planilhas, Word, ZIP) guardados nas pastas do NAS.
// Servidos pelo servico /mat/ da VPS (videoaulas-materiais.py), so para quem esta logado.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart' as ul;

import 'package:fladder/providers/user_provider.dart';

class Material_ {
  final String nome, arquivo, tipo, url;
  final String? miniatura;
  final int tamanho;
  Material_.fromJson(Map<String, dynamic> j)
      : nome = j['nome'] ?? '',
        arquivo = j['arquivo'] ?? '',
        tipo = (j['tipo'] ?? '').toString().toLowerCase(),
        url = j['url'] ?? '',
        miniatura = j['miniatura'],
        tamanho = (j['tamanho'] ?? 0) as int;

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

final materiaisDoItemProvider = FutureProvider.autoDispose.family<Map<String, List<Material_>>, String>(
    (ref, itemId) => _buscar(ref, 'mat/api/item/$itemId'));

final gruposMateriaisProvider = FutureProvider.autoDispose.family<Map<String, List<Material_>>, String>(
    (ref, raiz) => _buscar(ref, 'mat/api/grupos?raiz=${Uri.encodeQueryComponent(raiz)}'));

void abrirMaterial(Material_ m) {
  ul.launchUrl(Uri.base.resolve(m.url), webOnlyWindowName: '_blank');
}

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
class MaterialCard extends StatefulWidget {
  final Material_ m;
  final double largura;
  const MaterialCard(this.m, {this.largura = 170, super.key});
  @override
  State<MaterialCard> createState() => _MaterialCardState();
}

class _MaterialCardState extends State<MaterialCard> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = widget.m;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: () => abrirMaterial(m),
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
                      if (m.miniatura != null)
                        Image.network(Uri.base.resolve(m.miniatura!).toString(),
                            fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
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

/// Tela "Materiais": todos os grupos (pastas) de documentos de uma raiz do NAS.
class MateriaisScreen extends ConsumerStatefulWidget {
  const MateriaisScreen({super.key});
  @override
  ConsumerState<MateriaisScreen> createState() => _MateriaisScreenState();
}

class _MateriaisScreenState extends ConsumerState<MateriaisScreen> {
  static const raizes = ['OAB', 'Nata', 'Meus PDFs', 'Contabilidade', 'Direito Tributário', 'Legislação Tributária'];
  String raiz = 'OAB';
  String filtro = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dados = ref.watch(gruposMateriaisProvider(raiz));
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: const Color(0xFF141618),
        title: const Text('Materiais'),
        actions: [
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
          const SizedBox(width: 16),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: raizes
                .map((r) => ChoiceChip(
                      label: Text(r),
                      selected: r == raiz,
                      onSelected: (_) => setState(() => raiz = r),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          dados.when(
            loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text('Não foi possível carregar: $e'),
            data: (g) {
              final grupos = g.map((k, v) => MapEntry(
                  k, v.where((m) => filtro.isEmpty || m.nome.toLowerCase().contains(filtro) || k.toLowerCase().contains(filtro)).toList()))
                ..removeWhere((k, v) => v.isEmpty);
              if (grupos.isEmpty) return const Text('Nenhum material encontrado nesta pasta.');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: grupos.entries.map((e) => _grupo(context, e.key.isEmpty ? raiz : e.key, e.value)).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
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

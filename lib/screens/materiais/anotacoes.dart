import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/util/item_base_model/play_item_helpers.dart';
import 'package:fladder/util/nome_aula.dart';

/// videoaulas.online: anotacoes do aluno nas aulas. Cada uma guarda o segundo do video; o toque volta aquele
/// ponto. Ficam no servico /mat (VPS), por usuario: so quem escreveu ve.
class Anotacao {
  final int id, seg;
  final String item, texto, aula, curso;
  Anotacao.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        seg = j['seg'] as int,
        item = j['item'] ?? '',
        texto = j['texto'] ?? '',
        aula = nomeAula(j['aula'] ?? ''),
        curso = nomeAula(j['curso'] ?? '');
}

/// id da aula -> anotacoes dela, na ordem do video ('' = todas as do usuario)
final anotacoesProvider = FutureProvider.autoDispose.family<List<Anotacao>, String>((ref, item) async {
  final token = ref.watch(userProvider.select((u) => u?.credentials.token)) ?? '';
  if (token.isEmpty) return [];
  final r = await http.get(Uri.base.resolve('mat/api/anotacoes${item.isEmpty ? '' : '?item=$item'}'),
      headers: {'Authorization': 'MediaBrowser Token="$token"'});
  if (r.statusCode != 200) throw Exception('anotacoes: ${r.statusCode}');
  return ((jsonDecode(utf8.decode(r.bodyBytes))['anotacoes'] as List?) ?? []).map((e) => Anotacao.fromJson(e)).toList();
});

Future<bool> _enviar(WidgetRef ref, Map<String, dynamic> corpo) async {
  final token = ref.read(userProvider)?.credentials.token ?? '';
  try {
    final r = await http.post(Uri.base.resolve('mat/api/anotacoes'),
        headers: {'Authorization': 'MediaBrowser Token="$token"', 'Content-Type': 'application/json'},
        body: jsonEncode(corpo));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

String tempoAula(int seg) {
  String d2(int n) => n.toString().padLeft(2, '0');
  final h = seg ~/ 3600, m = (seg % 3600) ~/ 60, s = seg % 60;
  return h > 0 ? '$h:${d2(m)}:${d2(s)}' : '${d2(m)}:${d2(s)}';
}

/// Janela de anotacoes aberta no player, no ponto em que o video esta.
Future<void> abrirAnotacoes(BuildContext context,
        {required String item, required Duration posicao, required void Function(Duration) irPara}) =>
    showDialog(
      context: context,
      barrierDismissible: false, // toque fora sem querer nao perde o que foi escrito
      builder: (_) => _JanelaAnotacoes(item: item, seg: posicao.inSeconds, irPara: irPara),
    );

class _JanelaAnotacoes extends ConsumerStatefulWidget {
  final String item;
  final int seg;
  final void Function(Duration) irPara;
  const _JanelaAnotacoes({required this.item, required this.seg, required this.irPara});

  @override
  ConsumerState<_JanelaAnotacoes> createState() => _JanelaAnotacoesState();
}

class _JanelaAnotacoesState extends ConsumerState<_JanelaAnotacoes> {
  final _campo = TextEditingController();
  bool _gravando = false, _erro = false;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  /// true = nada pendente (gravou ou nao havia texto)
  Future<bool> _salvar() async {
    final texto = _campo.text.trim();
    if (texto.isEmpty) return true;
    if (_gravando) return false;
    setState(() {
      _gravando = true;
      _erro = false;
    });
    final ok = await _enviar(ref, {'acao': 'salvar', 'item': widget.item, 'seg': widget.seg, 'texto': texto});
    if (!mounted) return false;
    setState(() {
      _gravando = false;
      _erro = !ok;
      if (ok) _campo.clear();
    });
    if (ok) ref.invalidate(anotacoesProvider);
    return ok;
  }

  Future<void> _fechar() async {
    if (await _salvar() && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false, // voltar do celular tambem grava antes de fechar
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) _fechar();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('Anotar em ${tempoAula(widget.seg)}', style: Theme.of(context).textTheme.titleMedium),
                  ),
                  IconButton(tooltip: 'Fechar', onPressed: _fechar, icon: const Icon(Icons.close_rounded)),
                ]),
                const SizedBox(height: 4),
                TextField(
                  controller: _campo,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 4000,
                  buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      hintText: 'Escreva sua anotação…', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.end, spacing: 8, children: [
                  if (_erro) ...[
                    Expanded(child: Text('Não foi possível salvar. Tente de novo.', style: TextStyle(color: cs.error))),
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Descartar')),
                  ],
                  FilledButton(onPressed: _gravando ? null : _salvar, child: Text(_gravando ? 'Salvando…' : 'Salvar')),
                ]),
                ListaAnotacoes(
                  item: widget.item,
                  aoAbrir: (a) async {
                    if (!await _salvar() || !context.mounted) return;
                    Navigator.of(context).pop();
                    widget.irPara(Duration(seconds: a.seg));
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Anotacoes de uma aula: toque = ir para o ponto do video; lapis e lixeira em cada uma.
class ListaAnotacoes extends ConsumerWidget {
  final String item;
  final void Function(Anotacao) aoAbrir;
  const ListaAnotacoes({required this.item, required this.aoAbrir, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dados = ref.watch(anotacoesProvider(item));
    if (dados.hasError) {
      return const Padding(
          padding: EdgeInsets.only(top: 12), child: Text('Não foi possível carregar as anotações desta aula.'));
    }
    final lista = dados.value ?? const <Anotacao>[];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Text('Minhas anotações nesta aula (${lista.length})', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        for (final a in lista) LinhaAnotacao(a, aoAbrir: () => aoAbrir(a)),
      ],
    );
  }
}

class LinhaAnotacao extends ConsumerWidget {
  final Anotacao a;
  final VoidCallback aoAbrir;
  const LinhaAnotacao(this.a, {required this.aoAbrir, super.key});

  Future<void> _editar(BuildContext context, WidgetRef ref) async {
    final campo = TextEditingController(text: a.texto);
    final novo = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text('Anotação em ${tempoAula(a.seg)}'),
        content: SizedBox(
          width: 480,
          child: TextField(controller: campo, autofocus: true, minLines: 3, maxLines: 8, maxLength: 4000),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, campo.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    if (novo == null || novo.isEmpty || novo == a.texto) return;
    final ok = await _enviar(ref, {'acao': 'salvar', 'id': a.id, 'item': a.item, 'texto': novo});
    if (context.mounted) _depois(context, ref, ok);
  }

  Future<void> _excluir(BuildContext context, WidgetRef ref) async {
    final sim = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir esta anotação?'),
        content: Text(a.texto, maxLines: 4, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir')),
        ],
      ),
    );
    if (sim != true) return;
    final ok = await _enviar(ref, {'acao': 'excluir', 'id': a.id});
    if (context.mounted) _depois(context, ref, ok);
  }

  void _depois(BuildContext context, WidgetRef ref, bool ok) {
    ref.invalidate(anotacoesProvider);
    if (ok) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('Não foi possível gravar a alteração. Tente de novo.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Ok'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: aoAbrir,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: 'Assistir deste ponto',
              child: Container(
                margin: const EdgeInsets.only(top: 6, right: 10),
                padding: const EdgeInsets.fromLTRB(4, 3, 8, 3),
                decoration:
                    BoxDecoration(color: cs.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.play_arrow_rounded, size: 18, color: cs.primary),
                  Text(tempoAula(a.seg), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 13)),
                ]),
              ),
            ),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: Text(a.texto))),
            IconButton(
                tooltip: 'Alterar',
                visualDensity: VisualDensity.compact,
                onPressed: () => _editar(context, ref),
                icon: const Icon(Icons.edit_outlined, size: 18)),
            IconButton(
                tooltip: 'Excluir',
                visualDensity: VisualDensity.compact,
                onPressed: () => _excluir(context, ref),
                icon: const Icon(Icons.delete_outline_rounded, size: 18)),
          ],
        ),
      ),
    );
  }
}

/// Tela "Minhas anotacoes": todas, agrupadas por aula, com pesquisa.
void abrirMinhasAnotacoes(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MinhasAnotacoesScreen()));

class MinhasAnotacoesScreen extends ConsumerStatefulWidget {
  const MinhasAnotacoesScreen({super.key});

  @override
  ConsumerState<MinhasAnotacoesScreen> createState() => _MinhasAnotacoesScreenState();
}

class _MinhasAnotacoesScreenState extends ConsumerState<MinhasAnotacoesScreen> {
  String _q = '';

  Future<void> _assistir(Anotacao a) async {
    final api = ref.read(jellyApiProvider);
    ItemBaseModel? aula;
    try {
      final r = await api.api.usersUserIdItemsGet(userId: api.account?.id, ids: [a.item], enableUserData: true);
      final dto = r.body?.items?.firstOrNull;
      if (dto != null) aula = ItemBaseModel.fromBaseDto(dto, null);
    } catch (_) {}
    if (!mounted) return;
    if (aula == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Esta aula não está mais disponível no portal.')));
      return;
    }
    await aula.play(context, ref, startPosition: Duration(seconds: a.seg));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dados = ref.watch(anotacoesProvider(''));
    final q = _q.trim().toLowerCase();
    final porAula = <String, List<Anotacao>>{};
    for (final a in dados.value ?? const <Anotacao>[]) {
      if (q.isEmpty || '${a.texto} ${a.aula} ${a.curso}'.toLowerCase().contains(q)) {
        porAula.putIfAbsent(a.item, () => []).add(a);
      }
    }
    final aviso = dados.hasError
        ? 'Não foi possível carregar as anotações.'
        : dados.isLoading && !dados.hasValue
            ? 'Carregando…'
            : q.isNotEmpty
                ? 'Nenhuma anotação encontrada.'
                : 'Você ainda não fez anotações.\nDurante a aula, toque em "Anotar".';
    return Scaffold(
      appBar: AppBar(title: const Text('Minhas anotações')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Pesquisar nas anotações…',
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
              Expanded(
                child: porAula.isEmpty
                    ? Center(child: Text(aviso, textAlign: TextAlign.center))
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                        for (final l in porAula.values) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(l.first.aula.isEmpty ? 'Aula fora do portal' : l.first.aula,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          if (l.first.curso.isNotEmpty)
                            Text(l.first.curso, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                          for (final a in l) LinhaAnotacao(a, aoAbrir: () => _assistir(a)),
                        ],
                      ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/view_model.dart';
import 'package:fladder/providers/views_provider.dart';
import 'package:fladder/screens/materiais/anotacoes.dart';
import 'package:fladder/screens/materiais/materiais.dart';
import 'package:fladder/screens/materiais/progresso_cursos.dart';

/// videoaulas.online: botao "Videoaulas" da barra de baixo do celular. Antes os cursos so apareciam
/// abrindo o menu lateral. Lista os cursos por materia, na mesma ordem dos grupos do menu.
void abrirVideoaulas(BuildContext context, WidgetRef ref) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => VideoaulasScreen(abrirCurso: (v) => v.navigateToView(context, ref: ref)),
  ));
}

typedef _Curso = ({ViewModel view, String grupo});

class VideoaulasScreen extends ConsumerStatefulWidget {
  final void Function(ViewModel view) abrirCurso;
  const VideoaulasScreen({required this.abrirCurso, super.key});

  @override
  ConsumerState<VideoaulasScreen> createState() => _VideoaulasScreenState();
}

class _VideoaulasScreenState extends ConsumerState<VideoaulasScreen> {
  String filtro = '';
  String? materia; // null = todas

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final views = ref.watch(viewsProvider.select((v) => v.views));
    final grupos = ref.watch(menuGruposProvider).value?['videoaulas'] ?? const <GrupoMenu>[];
    final cursos = {
      for (final v in views)
        if (v.collectionType != CollectionType.playlists) v.id: v
    };

    // materia = 1a parte do grupo ("Direito/OAB" -> Direito); o restante aparece embaixo do nome do curso
    final porMateria = <String, List<_Curso>>{};
    final usados = <String>{};
    for (final g in grupos) {
      final partes = g.nome.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
      if (partes.isEmpty) continue;
      for (final id in g.itens) {
        final v = cursos[id];
        if (v == null || !usados.add(id)) continue;
        porMateria.putIfAbsent(partes.first, () => []).add((view: v, grupo: partes.skip(1).join('  ›  ')));
      }
    }
    final soltos = cursos.values.where((v) => !usados.contains(v.id)).toList();
    if (soltos.isNotEmpty) {
      porMateria
          .putIfAbsent(porMateria.isEmpty ? 'Cursos' : 'Outros cursos', () => [])
          .addAll(soltos.map((v) => (view: v, grupo: '')));
    }

    final q = _semAcento(filtro.trim());
    final linhas = <Widget>[];
    for (final m in porMateria.entries) {
      if (materia != null && m.key != materia) continue;
      final lista = q.isEmpty
          ? m.value
          : m.value.where((c) => _semAcento('${m.key} ${c.grupo} ${c.view.name}').contains(q)).toList();
      if (lista.isEmpty) continue;
      linhas.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
        child: Text(m.key,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
      ));
      linhas.addAll(lista.map(_linha));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Videoaulas'),
        actions: [
          IconButton(
            tooltip: 'Minhas anotações',
            icon: const Icon(Icons.edit_note_rounded),
            onPressed: () => abrirMinhasAnotacoes(context),
          ),
          IconButton(
            tooltip: 'Pesquisar aulas e PDFs',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => abrirBuscaGeral(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Filtrar cursos…',
                  prefixIcon: Icon(Icons.filter_list_rounded, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
                ),
                onChanged: (v) => setState(() => filtro = v),
              ),
            ),
            if (porMateria.length > 1)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final m in [null, ...porMateria.keys])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(m ?? 'Todas'),
                          selected: materia == m,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => materia = m),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: linhas.isEmpty
                  ? Center(child: Text(cursos.isEmpty ? 'Carregando os cursos…' : 'Nenhum curso encontrado.'))
                  : ListView(padding: const EdgeInsets.only(bottom: 24), children: linhas),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(_Curso c) {
    final cs = Theme.of(context).colorScheme;
    final (feitas, total) = ref.watch(progressoCursosProvider).value?[c.view.id] ?? (0, 0);
    return InkWell(
      onTap: () {
        Navigator.of(context).pop();
        widget.abrirCurso(c.view);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          spacing: 14,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 104,
                height: 58,
                color: cs.surfaceContainerHigh,
                child: Image.network(
                  Uri.base.resolve('jf/Items/${c.view.id}/Images/Primary?fillWidth=240&quality=80').toString(),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(Icons.video_library_outlined, color: cs.onSurfaceVariant),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(c.view.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  if (c.grupo.isNotEmpty)
                    Text(c.grupo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  if (total > 0)
                    Text(
                        feitas == 0
                            ? (total == 1 ? '1 aula' : '$total aulas')
                            : feitas >= total
                                ? 'Curso concluído'
                                : '$feitas de $total aulas',
                        style: TextStyle(fontSize: 12, color: feitas > 0 ? cs.primary : cs.onSurfaceVariant)),
                  if (feitas > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: LinearProgressIndicator(
                        value: feitas / total,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

String _semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç', para = 'aaaaaeeeeiiiiooooouuuuc';
  var r = s.toLowerCase();
  for (var i = 0; i < de.length; i++) {
    r = r.replaceAll(de[i], para[i]);
  }
  return r;
}

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/episode_model.dart';
import 'package:fladder/models/playback/playback_model.dart';
import 'package:fladder/providers/video_player_provider.dart';
import 'package:fladder/screens/library_search/widgets/plex_library_home.dart';
import 'package:fladder/util/fladder_image.dart';

/// videoaulas.online: coluna "Aulas desta secao" ao lado do video (estilo Udemy/Alura, pedido do
/// usuario em 07/12/2026). Concluidas com ✓, a atual destacada; clicar troca de aula sem sair do player.
class PainelAulas extends ConsumerStatefulWidget {
  final VoidCallback aoFechar;
  const PainelAulas({required this.aoFechar, super.key});

  @override
  ConsumerState<PainelAulas> createState() => _PainelAulasState();
}

class _PainelAulasState extends ConsumerState<PainelAulas> {
  final _scroll = ScrollController();
  String? _rolouPara;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final atual = ref.watch(playBackModel.select((v) => v?.item));
    final cs = Theme.of(context).colorScheme;
    final secao = atual?.parentId;
    final aulas = secao == null ? const <ItemBaseModel>[] : ref.watch(aulasColecaoProvider(secao)).value ?? const <ItemBaseModel>[];
    final nome = atual is EpisodeModel
        ? (atual.seriesName ?? '')
        : (secao == null ? '' : ref.watch(nomePastaProvider(secao)).value ?? '');
    final feitas = aulas.where((e) => e.userData.played).length;
    final idx = aulas.indexWhere((e) => e.id == atual?.id);
    // leva a aula atual para perto do topo quando abre ou troca de aula
    if (idx >= 0 && _rolouPara != atual?.id) {
      _rolouPara = atual?.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(((idx - 1) * 72.0).clamp(0, _scroll.position.maxScrollExtent));
        }
      });
    }
    return Material(
      color: const Color(0xFF15181B),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nome.isEmpty ? 'Aulas desta seção' : nome,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (aulas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(children: [
                      SizedBox(
                        width: 90,
                        child: LinearProgressIndicator(
                          value: feitas / aulas.length,
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(2),
                          backgroundColor: Colors.white12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('$feitas de ${aulas.length} concluídas',
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    ]),
                  ),
              ]),
            ),
            IconButton(tooltip: 'Fechar a lista de aulas', icon: const Icon(Icons.close), onPressed: widget.aoFechar),
          ]),
        ),
        const Divider(height: 1, color: Colors.white12),
        Expanded(
          child: aulas.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  controller: _scroll,
                  itemCount: aulas.length,
                  itemExtent: 72,
                  itemBuilder: (context, i) {
                    final e = aulas[i];
                    final eAtual = e.id == atual?.id;
                    final prog = e.userData.progress;
                    return Material(
                      color: eAtual ? cs.primary.withValues(alpha: 0.16) : Colors.transparent,
                      child: InkWell(
                        onTap: eAtual ? null : () => ref.read(playbackModelHelper).loadNewVideo(e),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border(left: BorderSide(color: eAtual ? cs.primary : Colors.transparent, width: 3)),
                          ),
                          padding: const EdgeInsets.fromLTRB(9, 8, 10, 8),
                          child: Row(children: [
                            SizedBox(
                              width: 22,
                              child: e.userData.played
                                  ? Icon(Icons.check_circle, size: 18, color: cs.primary)
                                  : eAtual
                                      ? Icon(Icons.play_arrow_rounded, size: 20, color: cs.primary)
                                      : Text('${i + 1}',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                            ),
                            const SizedBox(width: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: SizedBox(
                                width: 96,
                                height: 54,
                                child: Stack(fit: StackFit.expand, children: [
                                  FladderImage(
                                    image: e.images?.primary ?? e.images?.thumb,
                                    fit: BoxFit.cover,
                                    placeHolder: const ColoredBox(color: Colors.white10),
                                  ),
                                  if (prog > 0 && !e.userData.played)
                                    Align(
                                      alignment: Alignment.bottomCenter,
                                      child: LinearProgressIndicator(
                                          value: (prog / 100).clamp(0.0, 1.0).toDouble(),
                                          minHeight: 3,
                                          backgroundColor: Colors.black54),
                                    ),
                                ]),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(e.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: eAtual ? FontWeight.w700 : FontWeight.w500,
                                    color: eAtual ? cs.primary : null,
                                  )),
                            ),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// videoaulas.online: fileira "Top 10 mais assistidos" (estilo Netflix, com numeros grandes vazados).
// O ranking e calculado na VPS (videoaulas-top10.py) e publicado em /top10.json.

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/screens/shared/fladder_notification_overlay.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';

const filaNome = 'Fila de exibição';

/// Acha (ou cria) a playlist da fila de exibicao do usuario logado e devolve o id.
Future<String?> filaId(Ref ref, {bool criar = true}) async {
  final api = ref.read(jellyApiProvider);
  final uid = api.account?.id;
  final pl = await api.api.usersUserIdItemsGet(
    userId: uid,
    recursive: true,
    includeItemTypes: [BaseItemKind.playlist],
    searchTerm: filaNome,
  );
  final id = pl.body?.items?.firstWhere((e) => e.name == filaNome, orElse: () => const BaseItemDto()).id;
  if (id != null || !criar) return id;
  final r = await api.api.playlistsPost(body: CreatePlaylistDto(name: filaNome, ids: const [], userId: uid));
  return r.body?.id;
}

final filaIdProvider = FutureProvider.autoDispose<String?>((ref) => filaId(ref));

/// Adiciona o video (ou curso) a fila de exibicao do usuario logado.
/// [aSeguir] = "fura-fila": coloca o video na primeira posicao.
Future<void> adicionarNaFila(BuildContext context, WidgetRef ref, ItemBaseModel item, {bool aSeguir = false}) async {
  try {
    final id = await ref.read(filaIdProvider.future);
    if (id == null) throw Exception('fila nao encontrada');
    final api = ref.read(jellyApiProvider);
    final uid = api.account?.id;
    await api.api.playlistsPlaylistIdItemsPost(playlistId: id, ids: [item.id], userId: uid);
    if (aSeguir) {
      final itens = (await api.api.playlistsPlaylistIdItemsGet(playlistId: id, userId: uid)).body?.items ?? [];
      final entrada = itens.lastWhere((e) => e.id == item.id, orElse: () => const BaseItemDto());
      if (entrada.playlistItemId != null) {
        await api.api.playlistsPlaylistIdItemsItemIdMoveNewIndexPost(
            playlistId: id, itemId: entrada.playlistItemId, newIndex: 0);
      }
    }
    ref.invalidate(top10Provider);
    if (context.mounted) {
      FladderSnack.show(aSeguir ? 'Vai reproduzir a seguir: ${item.name}' : 'Adicionado à fila: ${item.name}',
          context: context);
    }
  } catch (e) {
    if (context.mounted) FladderSnack.show('Não foi possível adicionar à fila', context: context);
  }
}

/// "Fila de exibicao": playlist do usuario com os videos programados para assistir (na ordem da fila).
/// Se ainda nao existir, e criada vazia. Para enfileirar: menu da aula > Adicionar a playlist > Minha fila.
final top10Provider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  try {
    final api = ref.read(jellyApiProvider);
    final id = await filaId(ref);
    if (id == null) return [];
    final r = await api.api.playlistsPlaylistIdItemsGet(
      playlistId: id,
      userId: api.account?.id,
      limit: 10,
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    filaEntradas
      ..clear()
      ..addAll({for (final e in r.body?.items ?? []) if (e.id != null && e.playlistItemId != null) e.id!: e.playlistItemId!});
    return r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  } catch (_) {
    return [];
  }
});

/// id do item -> id da entrada na playlist (para "Tirar da fila")
final Map<String, String> filaEntradas = {};

Future<void> tirarDaFila(BuildContext context, WidgetRef ref, ItemBaseModel item) async {
  final api = ref.read(jellyApiProvider);
  final id = await ref.read(filaIdProvider.future);
  final entrada = filaEntradas[item.id];
  if (id == null || entrada == null) return;
  await api.api.playlistsPlaylistIdItemsDelete(playlistId: id, entryIds: [entrada]);
  ref.invalidate(top10Provider); // recarrega e renumera
  if (context.mounted) FladderSnack.show('Tirado da fila: ${item.name}', context: context);
}

/// Tira do "Continuar assistindo": zera o ponto de parada da aula (so do usuario logado).
Future<void> tirarDoContinuar(BuildContext context, WidgetRef ref, ItemBaseModel item) async {
  final api = ref.read(jellyApiProvider);
  await api.api.userItemsItemIdUserDataPost(
    userId: api.account?.id,
    itemId: item.id,
    body: const UpdateUserItemDataDto(playbackPositionTicks: 0, playedPercentage: 0),
  );
  ref.invalidate(continuarProvider);
  if (context.mounted) FladderSnack.show('Tirado de "Continuar assistindo": ${item.name}', context: context);
}

/// Continuar assistindo: as 10 ultimas aulas em andamento (numeradas como a fila).
final continuarProvider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.userItemsResumeGet(
      userId: api.account?.id,
      limit: 10,
      mediaTypes: [MediaType.video],
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    return r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  } catch (_) {
    return [];
  }
});

class ContinuarRow extends ConsumerWidget {
  final EdgeInsets padding;
  const ContinuarRow({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(continuarProvider).value ?? [];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<ItemBaseModel>(
        label: 'Continuar assistindo',
        items: items,
        height: 170,
        contentPadding: padding,
        itemBuilder: (context, i) => _Top10Card(position: i + 1, item: items[i], noContinuar: true),
      ),
    );
  }
}

class Top10Row extends ConsumerWidget {
  final EdgeInsets padding;
  const Top10Row({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(top10Provider);
    final items = async.value ?? [];
    if (items.isEmpty) {
      if (async.isLoading) return const SizedBox.shrink();
      return Padding(
        padding: padding.copyWith(top: 4, bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fila de exibição', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text('Sua fila está vazia. No menu ⋮ de qualquer aula ou curso, escolha "Adicionar à fila de exibição".',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<ItemBaseModel>(
        label: 'Fila de exibição',
        items: items,
        height: 170,
        contentPadding: padding,
        itemBuilder: (context, i) => _Top10Card(position: i + 1, item: items[i], naFila: true),
      ),
    );
  }
}

class _Top10Card extends ConsumerStatefulWidget {
  final int position;
  final ItemBaseModel item;
  final bool naFila;
  final bool noContinuar;
  const _Top10Card({required this.position, required this.item, this.naFila = false, this.noContinuar = false});

  @override
  ConsumerState<_Top10Card> createState() => _Top10CardState();
}

class _Top10CardState extends ConsumerState<_Top10Card> {
  bool hover = false;

  TextStyle _numStyle(Paint p) => TextStyle(
        fontFamily: 'Montserrat',
        fontSize: 186, // altura do algarismo (Montserrat Black ~0,75 em) = altura da miniatura
        height: 1.0,
        fontWeight: FontWeight.w900,
        letterSpacing: widget.position >= 10 ? -10 : 0,
        foreground: p,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const thumbW = 250.0;
    const thumbH = thumbW * 9 / 16;
    // largura real do algarismo (para a miniatura encostar nele, como na Netflix)
    final tp = TextPainter(
      text: TextSpan(text: '${widget.position}', style: _numStyle(Paint())),
      textDirection: TextDirection.ltr,
    )..layout();
    final numW = tp.width;
    final sobreposicao = numW * 0.28; // a miniatura cobre ~1/4 do lado direito do numero (como na Netflix)
    // alinha a BASE do algarismo com a base da miniatura
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    const baseY = 166.0; // base da miniatura dentro do item (altura 170, margem 4)
    final numTop = baseY - baseline - 18; // ajuste fino medido na tela (overshoot do glifo)
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: () => widget.item.navigateTo(context, ref: ref),
        child: SizedBox(
          width: numW - sobreposicao + thumbW + 44, // 44 = espaco ate o proximo numero
          height: 170,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomLeft,
            children: [
              // numero no estilo Netflix: algarismo geometrico pesado, miolo da cor do fundo,
              // contorno cinza fino em degrade (mais claro embaixo)
              Positioned(
                left: 0,
                top: numTop,
                child: Stack(
                  children: [
                    Text('${widget.position}', style: _numStyle(Paint()..color = cs.surface)),
                    // contorno em degrade (shader direto no pincel: cobre o glifo inteiro, sem pontas brancas)
                    Text(
                      '${widget.position}',
                      style: _numStyle(Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2.0
                        ..shader = const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF3C3C3C), Color(0xFF8A8A8A)],
                        ).createShader(const Rect.fromLTWH(0, -40, 400, 240))),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: numW - sobreposicao,
                bottom: 4,
                child: AnimatedScale(
                  scale: 1.0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    width: thumbW,
                    height: thumbH,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(-4, 0))],
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: cs.primary.withValues(alpha: hover ? 1 : 0), width: 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(color: cs.surfaceContainerHigh),
                          FladderImage(
                            image: widget.item.images?.primary ?? widget.item.images?.thumb,
                            fit: BoxFit.cover,
                          ),
                          Align(
                            alignment: Alignment.bottomLeft,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black87],
                                ),
                              ),
                              child: Text(
                                widget.item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ),
                          if (widget.naFila || widget.noContinuar)
                            Positioned(
                              top: 4,
                              right: 4,
                              child: AnimatedOpacity(
                                opacity: hover ? 1 : 0,
                                duration: const Duration(milliseconds: 150),
                                child: Material(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    tooltip: widget.naFila ? 'Tirar da fila de exibição' : 'Tirar de Continuar assistindo',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white),
                                    onPressed: () => widget.naFila
                                        ? tirarDaFila(context, ref, widget.item)
                                        : tirarDoContinuar(context, ref, widget.item),
                                  ),
                                ),
                              ),
                            ),
                          if (widget.item.userData.progress > 0)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: LinearProgressIndicator(
                                value: (widget.item.userData.progress / 100).clamp(0.0, 1.0).toDouble(),
                                minHeight: 3,
                                color: cs.primary,
                                backgroundColor: Colors.black54,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

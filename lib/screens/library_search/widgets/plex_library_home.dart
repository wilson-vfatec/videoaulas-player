import 'dart:async';
import 'package:collection/collection.dart';
import 'package:fladder/models/view_model.dart';
import 'package:fladder/providers/views_provider.dart';
import 'package:fladder/providers/dashboard_provider.dart';
import 'package:auto_route/auto_route.dart';
// videoaulas.online: aba "Recomendado" da biblioteca, no estilo do Plex.
// Fileiras de miniaturas 16:9: Continuar assistindo, Adicionado recentemente, Videos nao assistidos.
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/episode_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';
import 'package:fladder/screens/materiais/materiais.dart';
import 'package:fladder/widgets/shared/alternar_selo.dart';
import 'package:fladder/util/item_base_model/play_item_helpers.dart';

class PlexRowData {
  final String label;
  final List<ItemBaseModel> items;
  const PlexRowData(this.label, this.items);
}

final plexLibraryRowsProvider = FutureProvider.autoDispose.family<List<PlexRowData>, (String, String)>((ref, args) async {
  final (parentId, libraryName) = args;
  final api = ref.read(jellyApiProvider);
  const kinds = [BaseItemKind.episode, BaseItemKind.movie];
  const fields = [ItemFields.primaryimageaspectratio, ItemFields.overview];
  const images = [ImageType.primary, ImageType.thumb];

  Future<List<ItemBaseModel>> load({List<ItemFilter>? filters, required List<ItemSortBy> sortBy, SortOrder order = SortOrder.ascending}) async {
    final resp = await api.api.usersUserIdItemsGet(
      userId: api.account?.id,
      parentId: parentId,
      recursive: true,
      includeItemTypes: kinds,
      sortBy: sortBy,
      sortOrder: [order],
      filters: filters,
      limit: 24,
      fields: fields,
      enableUserData: true,
      enableImageTypes: images,
      imageTypeLimit: 1,
    );
    return resp.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  }

  Future<List<ItemBaseModel>> nextUp() async {
    final resp = await api.showsNextUpGet(
      parentId: parentId,
      limit: 24,
      fields: fields,
      enableUserData: true,
      enableImageTypes: images,
      imageTypeLimit: 1,
    );
    return resp.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
  }

  final results = await Future.wait([
    load(filters: [ItemFilter.isresumable], sortBy: [ItemSortBy.dateplayed], order: SortOrder.descending),
    nextUp(),
    load(sortBy: [ItemSortBy.datecreated, ItemSortBy.sortname], order: SortOrder.descending),
    load(filters: [ItemFilter.isunplayed], sortBy: [ItemSortBy.seriessortname, ItemSortBy.parentindexnumber, ItemSortBy.indexnumber, ItemSortBy.sortname]),
  ]);
  return [
    PlexRowData('Continuar assistindo', results[0]),
    PlexRowData('Próximas aulas', results[1]),
    PlexRowData('Adicionado recentemente em $libraryName', results[2]),
    PlexRowData('Vídeos não assistidos', results[3]),
  ].where((r) => r.items.isNotEmpty).toList();
});

/// Cabecalho da biblioteca: titulo a esquerda, abas Recomendado | Biblioteca no centro.
class PlexLibraryHeader extends StatelessWidget {
  final String title;
  final String? itemId;
  final bool recommended;
  final ValueChanged<bool> onChanged;
  const PlexLibraryHeader({required this.title, this.itemId, required this.recommended, required this.onChanged, super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // videoaulas.online: no celular a busca e os materiais viram icones, para o nome do curso caber
    final celular = AdaptiveLayout.viewSizeOf(context) == ViewSize.phone;
    Widget tab(String label, bool selected, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: selected ? cs.primary : Colors.transparent, width: 2)),
            ),
            child: Text(label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: selected ? cs.primary : cs.onSurfaceVariant,
                )),
          ),
        );
    return Padding(
      padding: EdgeInsetsDirectional.only(start: AdaptiveLayout.of(context).sideBarWidth + (celular ? 4 : 12), end: celular ? 8 : 24, top: 8, bottom: 8),
      child: Row(
        children: [
          // videoaulas.online: voltar no titulo da tela do curso (saiu do topo do site)
          IconButton(
            tooltip: 'Voltar',
            onPressed: () => context.router.maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(title,
                maxLines: celular ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: cs.onSurface)),
          ),
          if (itemId != null) ...[
            // videoaulas.online: busca so nas aulas deste curso (pedido do usuario em 07/12/2026)
            Consumer(
              builder: (context, ref, _) {
                Future<void> buscar() async {
                  final aula = await showDialog<ItemBaseModel>(
                      context: context, builder: (_) => BuscaNoCurso(parentId: itemId!, titulo: title));
                  if (aula != null && context.mounted) aula.play(context, ref);
                }

                return celular
                    ? IconButton(
                        tooltip: 'Buscar no curso', onPressed: buscar, icon: const Icon(Icons.search_rounded))
                    : OutlinedButton.icon(
                        onPressed: buscar,
                        icon: const Icon(Icons.search_rounded, size: 20),
                        label: const Text('Buscar no curso'),
                      );
              },
            ),
            if (!celular) const SizedBox(width: 8),
            BotaoMateriais(itemId: itemId!, compacto: celular),
          ],

        ],
      ),
    );
  }
}

/// Lista de fileiras (slivers) da aba Recomendado.
class PlexLibraryRows extends ConsumerWidget {
  final String parentId;
  final String libraryName;
  const PlexLibraryRows({required this.parentId, required this.libraryName, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(plexLibraryRowsProvider((parentId, libraryName)));
    final start = AdaptiveLayout.of(context).sideBarWidth + 24;
    return rows.when(
      loading: () => const SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
      error: (e, _) => SliverFillRemaining(child: Center(child: Text('Não foi possível carregar: $e'))),
      data: (rows) => rows.isEmpty
          ? const SliverFillRemaining(child: Center(child: Text('Nenhuma aula nesta biblioteca ainda.')))
          : SliverLayoutBuilder(builder: (context, constraints) {
              // videoaulas.online: largura das miniaturas calculada para caber um numero inteiro por tela
              const gap = 8.0; // mesmo espacamento do HorizontalList
              final avail = constraints.crossAxisExtent - start - 24;
              final cols = ((avail + gap) / (300 + gap)).floor().clamp(2, 8);
              final cardW = (avail - gap * (cols - 1)) / cols;
              return SliverList.list(
                children: rows
                    .map((row) => Padding(
                          padding: const EdgeInsets.only(bottom: 28),
                          child: HorizontalList<ItemBaseModel>(
                            label: row.label,
                            items: row.items,
                            height: cardW * 9 / 16 + 52,
                            contentPadding:
                                EdgeInsetsDirectional.only(start: start, end: 24).resolve(Directionality.of(context)),
                            itemBuilder: (context, i) => _PlexCard(item: row.items[i], width: cardW),
                          ),
                        ))
                    .toList(),
              );
            }),
    );
  }
}

class _PlexCard extends ConsumerStatefulWidget {
  final ItemBaseModel item;
  final double width;
  const _PlexCard({required this.item, this.width = 360});

  @override
  ConsumerState<_PlexCard> createState() => _PlexCardState();
}

class _PlexCardState extends ConsumerState<_PlexCard> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final cs = Theme.of(context).colorScheme;
    final sub = item is EpisodeModel ? item.seriesName : null;
    final progress = item.userData.progress;
    return SizedBox(
      width: widget.width,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => hover = true),
        onExit: (_) => setState(() => hover = false),
        child: GestureDetector(
          onTap: () => item.navigateTo(context, ref: ref),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedScale(
                scale: 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: cs.primary.withValues(alpha: hover ? 1 : 0), width: 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(color: cs.surfaceContainerHigh),
                          FladderImage(
                            image: item.images?.primary ?? item.images?.thumb,
                            fit: BoxFit.cover,
                            placeHolder: Center(child: Icon(Icons.play_circle_outline, size: 40, color: cs.onSurfaceVariant)),
                          ),
                          AnimatedOpacity(
                            opacity: hover ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Container(
                              color: Colors.black.withValues(alpha: 0.35),
                              child: Center(
                                child: Material(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  shape: const CircleBorder(side: BorderSide(color: Colors.white70, width: 1.5)),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => item.play(context, ref),
                                    child: const SizedBox.square(
                                      dimension: 52,
                                      child: Icon(Icons.play_arrow_rounded, size: 34, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (progress > 0)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: LinearProgressIndicator(
                                value: (progress / 100).clamp(0.0, 1.0).toDouble(),
                                minHeight: 4,
                                color: cs.primary,
                                backgroundColor: Colors.black54,
                              ),
                            ),
                          if (item.userData.played)
                            Positioned(
                                top: 6,
                                right: 6,
                                child: AlternarSelo(
                                  item: item,
                                  tipo: SeloTipo.assistido,
                                  aoMudar: (_) {
                                    ref.invalidate(assistidosColecaoProvider);
                                    ref.invalidate(aulasColecaoProvider);
                                    ref.invalidate(ultimaAulaProvider);
                                  },
                                  child: Icon(Icons.check_circle, size: 20, color: cs.primary),
                                )),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: cs.onSurface, fontWeight: FontWeight.w400)),
              if (sub != null && sub.isNotEmpty)
                Text(sub,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

/// videoaulas.online: onde o usuario parou nesta biblioteca (por usuario logado).
/// - ultima aula pela metade -> continuar dela (do ponto exato)
/// - ultima aula terminada   -> sugerir a proxima da sequencia
class OndeParou {
  final ItemBaseModel item;
  final bool proxima;
  final bool inicio; // nada assistido ainda: sugere a primeira aula
  const OndeParou(this.item, this.proxima, {this.inicio = false});
}

final ultimaAulaProvider = FutureProvider.autoDispose.family<OndeParou?, String>((ref, parentId) async {
  // recarrega quando o player fecha
  ref.watch(dashboardProvider.select((s) => s.resumeVideo));
  try {
    final api = ref.read(jellyApiProvider);
    final uid = api.account?.id;
    final r = await api.api.usersUserIdItemsGet(
      userId: uid,
      parentId: parentId,
      recursive: true,
      includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
      sortBy: [ItemSortBy.dateplayed],
      sortOrder: [SortOrder.descending],
      limit: 5,
      enableUserData: true,
      fields: [ItemFields.parentid],
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    final ultimo = (r.body?.items ?? []).map((e) => ItemBaseModel.fromBaseDto(e, ref)).where((e) => e.userData.lastPlayed != null).firstOrNull;
    if (ultimo == null) {
      // videoaulas.online: nada assistido nesta colecao - destaca a primeira aula
      final p = await api.api.usersUserIdItemsGet(
        userId: uid,
        parentId: parentId,
        recursive: true,
        includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
        // curso com modulos (series): primeiro o modulo pela ordem do nome ("01 - Modulo I"...)
        sortBy: [ItemSortBy.seriessortname, ItemSortBy.parentindexnumber, ItemSortBy.indexnumber, ItemSortBy.sortname],
        limit: 1,
        enableUserData: true,
      fields: [ItemFields.parentid],
        enableImageTypes: [ImageType.primary, ImageType.thumb],
        imageTypeLimit: 1,
      );
      final primeira = (p.body?.items ?? []).map((e) => ItemBaseModel.fromBaseDto(e, ref)).firstOrNull;
      return primeira == null ? null : OndeParou(primeira, true, inicio: true);
    }
    if (!ultimo.userData.played) return OndeParou(ultimo, false);
    // terminou: procura a proxima aula na mesma sequencia (curso ou biblioteca)
    final pai = ultimo is EpisodeModel ? ultimo.parentId : parentId;
    final seq = await api.api.usersUserIdItemsGet(
      userId: uid,
      parentId: pai,
      recursive: true,
      includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
      sortBy: [ItemSortBy.parentindexnumber, ItemSortBy.indexnumber, ItemSortBy.sortname],
      enableUserData: true,
      fields: [ItemFields.parentid],
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    final lista = (seq.body?.items ?? []).map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList();
    final i = lista.indexWhere((e) => e.id == ultimo.id);
    final prox = i >= 0 ? lista.skip(i + 1).where((e) => !e.userData.played).firstOrNull : null;
    return prox != null ? OndeParou(prox, true) : OndeParou(ultimo, false);
  } catch (_) {
    return null;
  }
});

/// videoaulas.online: aulas da colecao assistidas por ultimo (mais recente primeiro), para a fileira
/// abaixo do destaque.
final assistidosColecaoProvider = FutureProvider.autoDispose.family<List<ItemBaseModel>, String>((ref, parentId) async {
  ref.watch(dashboardProvider.select((s) => s.resumeVideo)); // recarrega quando o player fecha
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.usersUserIdItemsGet(
      userId: api.account?.id,
      parentId: parentId,
      recursive: true,
      includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
      sortBy: [ItemSortBy.dateplayed],
      sortOrder: [SortOrder.descending],
      limit: 150,
      enableUserData: true,
      fields: [ItemFields.parentid],
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    return (r.body?.items ?? [])
        .map((e) => ItemBaseModel.fromBaseDto(e, ref))
        .where((e) => e.userData.lastPlayed != null)
        .toList();
  } catch (_) {
    return [];
  }
});

class _AssistidosColecao extends ConsumerWidget {
  final String parentId;
  final String? semId; // a aula que ja esta no destaque
  final bool Function(ItemBaseModel)? daSecao; // so as aulas da secao/colecao selecionada
  const _AssistidosColecao({required this.parentId, this.semId, this.daSecao});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itens = (ref.watch(assistidosColecaoProvider(parentId)).value ?? const <ItemBaseModel>[])
        .where((e) => e.id != semId && (daSecao?.call(e) ?? true))
        .take(10)
        .toList();
    if (itens.isEmpty) return const SizedBox.shrink();
    final start = AdaptiveLayout.of(context).sideBarWidth + 24;
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      final avail = c.maxWidth - start - 24;
      // videoaulas.online: cartoes menores (~2/3), como a fileira de PDFs da Biblioteca
      final cols = ((avail + gap) / (200 + gap)).floor().clamp(3, 12);
      final cardW = (avail - gap * (cols - 1)) / cols;
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: HorizontalList<ItemBaseModel>(
          label: 'Assistidos por último nesta coleção',
          items: itens,
          height: cardW * 9 / 16 + 52,
          contentPadding: EdgeInsetsDirectional.only(start: start, end: 24).resolve(Directionality.of(context)),
          itemBuilder: (context, i) => _PlexCard(item: itens[i], width: cardW),
        ),
      );
    });
  }
}

/// videoaulas.online: todas as aulas da colecao na ordem do curso (para navegar no destaque).
final aulasColecaoProvider = FutureProvider.autoDispose.family<List<ItemBaseModel>, String>((ref, parentId) async {
  ref.watch(dashboardProvider.select((s) => s.resumeVideo));
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.usersUserIdItemsGet(
      userId: api.account?.id,
      parentId: parentId,
      recursive: true,
      includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
      sortBy: [ItemSortBy.seriessortname, ItemSortBy.parentindexnumber, ItemSortBy.indexnumber, ItemSortBy.sortname],
      enableUserData: true,
      fields: [ItemFields.parentid],
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    return (r.body?.items ?? []).map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList();
  } catch (_) {
    return [];
  }
});

/// videoaulas.online: nome da pasta (subcolecao) da aula, para cursos por pastas como o 3D.
final nomePastaProvider = FutureProvider.autoDispose.family<String, String>((ref, id) async {
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.itemsItemIdGet(userId: api.account?.id, itemId: id);
    final b = r.body;
    if (b == null || b.type == BaseItemKind.collectionfolder) return '';
    return b.name ?? '';
  } catch (_) {
    return '';
  }
});

class UltimaAulaBanner extends ConsumerStatefulWidget {
  final String parentId;
  const UltimaAulaBanner({required this.parentId, super.key});

  @override
  ConsumerState<UltimaAulaBanner> createState() => _UltimaAulaBannerState();
}

class _UltimaAulaBannerState extends ConsumerState<UltimaAulaBanner> {
  int? _sel; // aula escolhida no navegador (indice na lista do curso); null = onde parou

  String get parentId => widget.parentId;

  @override
  Widget build(BuildContext context) {
    final onde = ref.watch(ultimaAulaProvider(parentId)).value;
    if (onde == null) return const SizedBox.shrink();
    // so as aulas da secao (capitulo/serie) da aula de onde parou; o total e o da secao
    String secao(ItemBaseModel e) => e is EpisodeModel ? (e.seriesName ?? '') : (e.parentId ?? '');
    final todas = ref.watch(aulasColecaoProvider(parentId)).value ?? const <ItemBaseModel>[];
    final aulas = todas.where((e) => secao(e) == secao(onde.item)).toList();
    final idxOnde = aulas.indexWhere((e) => e.id == onde.item.id);
    final sel = (_sel != null && _sel! < aulas.length) ? _sel : null;
    final mostra = sel == null || sel == idxOnde ? onde : OndeParou(aulas[sel], false);
    int feitas(List<ItemBaseModel> l) => l.where((e) => e.userData.played).length;
    final pid = onde.item.parentId;
    final nomeSecao = onde.item is EpisodeModel
        ? (onde.item as EpisodeModel).seriesName ?? ''
        : (pid == null || pid == parentId ? '' : ref.watch(nomePastaProvider(pid)).value ?? '');
    final progresso = [
      if (aulas.length > 1 && aulas.length < todas.length && nomeSecao.isNotEmpty)
        (nomeSecao.split(RegExp(r'\s{2,}| - ')).first, feitas(aulas), aulas.length),
      if (todas.length > 1) ('Curso', feitas(todas), todas.length),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _destaque(context, ref, mostra,
          navegando: sel != null && sel != idxOnde,
          pos: sel ?? idxOnde,
          total: aulas.length,
          progresso: progresso,
          pasta: nomeSecao),
      _AssistidosColecao(parentId: parentId, semId: onde.item.id, daSecao: (e) => secao(e) == secao(onde.item)),
    ]);
  }

  // videoaulas.online: navegador entre as aulas do curso: « primeira  ‹ anterior  N / total  proxima ›  ultima »
  Widget _navegador(BuildContext context, int pos, int total) {
    final cs = Theme.of(context).colorScheme;
    void ir(int i) => setState(() => _sel = i.clamp(0, total - 1));
    Widget botao(IconData icone, String dica, int? destino) => Tooltip(
          message: dica,
          child: SizedBox(
            width: 40,
            height: 36,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: cs.primary,
                disabledForegroundColor: cs.onSurface.withValues(alpha: 0.3),
                side: BorderSide(color: cs.outlineVariant),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: destino == null ? null : () => ir(destino),
              child: Icon(icone, size: 20),
            ),
          ),
        );
    final temAnt = pos > 0, temProx = pos < total - 1;
    return Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
      botao(Icons.keyboard_double_arrow_left_rounded, 'Primeira aula', temAnt ? 0 : null),
      botao(Icons.chevron_left_rounded, 'Aula anterior', temAnt ? pos - 1 : null),
      Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Text('${pos + 1} / $total', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700)),
      ),
      botao(Icons.chevron_right_rounded, 'Próxima aula', temProx ? pos + 1 : null),
      botao(Icons.keyboard_double_arrow_right_rounded, 'Última aula', temProx ? total - 1 : null),
    ]);
  }

  Widget _destaque(BuildContext context, WidgetRef ref, OndeParou onde,
      {bool navegando = false,
      int pos = -1,
      int total = 0,
      List<(String, int, int)> progresso = const [],
      String pasta = ''}) {
    final item = onde.item;
    final cs = Theme.of(context).colorScheme;
    final sub = item is EpisodeModel ? item.seriesName : (pasta.isEmpty ? null : pasta);
    final progress = item.userData.progress;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: AdaptiveLayout.of(context).sideBarWidth + 24, end: 24, bottom: 20),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: cs.outlineVariant),
        ),
        // videoaulas.online: no celular a capa fica em cima e o texto embaixo (lado a lado o texto
        // ficava numa coluna estreita, uma letra por linha, e o quadro esticava)
        child: LayoutBuilder(builder: (context, c) {
          final estreito = c.maxWidth < 560;
          final capaW = estreito ? c.maxWidth : 320.0;
          final texto = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  // o botao abaixo ja diz "Continuar de onde parou": o rotulo fica so para a proxima aula
                  if (navegando)
                    Text('Aula ${pos + 1} de $total', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600))
                  else if (onde.proxima)
                    Text(onde.inicio ? 'Primeira aula' : 'Próxima aula',
                        style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                  Text(item.name, style: Theme.of(context).textTheme.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (sub != null && sub.isNotEmpty) Text(sub, style: TextStyle(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: () => item.play(context, ref),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(navegando
                        ? (progress > 0 && !item.userData.played ? 'Continuar esta aula' : 'Assistir esta aula')
                        : onde.inicio
                            ? 'Começar pela primeira aula'
                            : onde.proxima
                                ? 'Assistir a próxima aula'
                                : 'Continuar de onde parou'),
                  ),
                  // videoaulas.online: progresso da secao e do curso (aulas concluidas)
                  for (final (rot, f, t) in progresso)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                        SizedBox(
                          width: 150,
                          child: LinearProgressIndicator(
                            value: t == 0 ? 0 : f / t,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(3),
                            backgroundColor: cs.surfaceContainerHighest,
                          ),
                        ),
                        Flexible(
                          child: Text('$rot: $f de $t aulas concluídas (${t == 0 ? 0 : (f * 100 / t).round()}%)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                        ),
                      ]),
                    ),
                  if (total > 1 && pos >= 0) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      _navegador(context, pos, total),
                      if (navegando)
                        TextButton.icon(
                          onPressed: () => setState(() => _sel = null),
                          icon: const Icon(Icons.history_rounded, size: 18),
                          label: const Text('Onde parei'),
                        ),
                    ]),
                  ],
                ],
              );
          final capa = SizedBox(width: capaW, child: _PlexCard(item: item, width: capaW));
          return estreito
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [capa, texto])
              : Row(children: [capa, const SizedBox(width: 20), Expanded(child: texto)]);
        }),
      ),
    );
  }
}


final buscaCursoProvider =
    FutureProvider.family<List<ItemBaseModel>, (String, String)>((ref, args) async {
  final (parentId, termo) = args;
  final api = ref.read(jellyApiProvider);
  final r = await api.api.usersUserIdItemsGet(
    userId: api.account?.id,
    parentId: parentId,
    recursive: true,
    searchTerm: termo,
    includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie, BaseItemKind.video],
    sortBy: [ItemSortBy.seriessortname, ItemSortBy.parentindexnumber, ItemSortBy.indexnumber, ItemSortBy.sortname],
    limit: 60,
    fields: [ItemFields.parentid],
    enableUserData: true,
    enableImageTypes: [ImageType.primary, ImageType.thumb],
    imageTypeLimit: 1,
  );
  return (r.body?.items ?? []).map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList();
});

/// videoaulas.online: busca dentro do curso - digita parte do nome ("dividendos") e vai direto a aula.
class BuscaNoCurso extends ConsumerStatefulWidget {
  final String parentId;
  final String titulo;
  const BuscaNoCurso({required this.parentId, required this.titulo, super.key});

  @override
  ConsumerState<BuscaNoCurso> createState() => _BuscaNoCursoState();
}

class _BuscaNoCursoState extends ConsumerState<BuscaNoCurso> {
  final _ctl = TextEditingController();
  Timer? _espera;
  List<ItemBaseModel> _res = [];
  bool _buscando = false;
  String _ultimo = '';

  @override
  void dispose() {
    _espera?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  void _digitou(String t) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () => _buscar(t.trim()));
  }

  Future<void> _buscar(String t) async {
    _ultimo = t;
    if (t.length < 2) {
      setState(() => _res = []);
      return;
    }
    setState(() => _buscando = true);
    try {
      final lista = await ref.read(buscaCursoProvider((widget.parentId, t)).future);
      if (!mounted || t != _ultimo) return;
      setState(() => _res = lista);
    } catch (_) {
      if (mounted) setState(() => _res = []);
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  String _pasta(ItemBaseModel e) {
    if (e is EpisodeModel) return e.seriesName ?? '';
    final pid = e.parentId;
    if (pid == null || pid == widget.parentId) return '';
    return ref.watch(nomePastaProvider(pid)).value ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = _ctl.text.trim();
    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 640),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctl,
                  autofocus: true,
                  onChanged: _digitou,
                  onSubmitted: (v) {
                    if (_res.isNotEmpty) _abrir(_res.first);
                  },
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'Buscar aula em ${widget.titulo}…',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: _buscando
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                        : null,
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.close), tooltip: 'Fechar', onPressed: () => Navigator.pop(context)),
            ]),
          ),
          if (t.length >= 2 && !_buscando && _res.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Nenhuma aula com "$t" neste curso.', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          if (t.length < 2)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Digite parte do nome da aula ou da pasta (ex.: dividendos).',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          if (_res.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: _res.length,
                itemBuilder: (context, i) {
                  final e = _res[i];
                  final pasta = _pasta(e);
                  final prog = e.userData.progress;
                  return ListTile(
                    onTap: () => _abrir(e),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        width: 112,
                        height: 63,
                        child: Stack(fit: StackFit.expand, children: [
                          FladderImage(
                            image: e.images?.primary ?? e.images?.thumb,
                            fit: BoxFit.cover,
                            placeHolder: Icon(Icons.play_circle_outline, color: cs.onSurfaceVariant),
                          ),
                          if (prog > 0 && !e.userData.played)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: LinearProgressIndicator(
                                  value: (prog / 100).clamp(0.0, 1.0).toDouble(), minHeight: 3, backgroundColor: Colors.black54),
                            ),
                        ]),
                      ),
                    ),
                    title: Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: pasta.isEmpty ? null : Text(pasta, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: e.userData.played
                        ? Tooltip(message: 'Já assistida', child: Icon(Icons.check_circle, color: cs.primary))
                        : const Icon(Icons.play_arrow_rounded),
                  );
                },
              ),
            ),
        ]),
      ),
    );
  }

  // devolve a aula para a tela do curso tocar (o contexto desta janela some ao fechar)
  void _abrir(ItemBaseModel e) => Navigator.pop(context, e);
}

class CursoDaAula {
  final ViewModel? view;
  final String nome, pasta;
  final List<ItemBaseModel> aulas;
  const CursoDaAula(this.view, this.nome, this.pasta, this.aulas);
}

/// videoaulas.online: curso (colecao) e aulas da mesma pasta, para a pagina das aulas avulsas ("filmes").
final cursoDaAulaProvider = FutureProvider.autoDispose.family<CursoDaAula?, String>((ref, id) async {
  try {
    final api = ref.read(jellyApiProvider);
    final acima = (await api.api.itemsItemIdAncestorsGet(itemId: id, userId: api.account?.id)).body ?? [];
    if (acima.isEmpty) return null;
    final views = ref.read(viewsProvider).views;
    final curso = views.firstWhereOrNull((v) => acima.any((a) => a.id == v.id));
    final pasta = acima.first;
    final aulas = await ref.watch(aulasColecaoProvider(pasta.id ?? '').future);
    // nome completo da colecao ("Processo do Trabalho · Marcelo Sobral"); no menu ele pode estar encurtado
    return CursoDaAula(curso, acima.firstWhereOrNull((a) => a.id == curso?.id)?.name ?? pasta.name ?? '',
        pasta.id == curso?.id ? '' : pasta.name ?? '', aulas.any((e) => e.id == id) ? aulas : const []);
  } catch (_) {
    return null;
  }
});

/// Fileira "Aulas do curso" na pagina da aula: abre ja na aula atual, que fica apagada.
class AulasDoCursoRow extends ConsumerWidget {
  final String itemId;
  final EdgeInsets padding;
  const AulasDoCursoRow({required this.itemId, required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curso = ref.watch(cursoDaAulaProvider(itemId)).value;
    if (curso == null || curso.aulas.length < 2) return const SizedBox.shrink();
    final atual = curso.aulas.indexWhere((e) => e.id == itemId);
    const w = 230.0;
    return HorizontalList<ItemBaseModel>(
      // no celular o texto longo era cortado pelas setas
      label: MediaQuery.sizeOf(context).width < 600
          ? 'Aula ${atual + 1} de ${curso.aulas.length}'
          : 'Aulas do curso (${atual + 1} de ${curso.aulas.length})',
      items: curso.aulas,
      startIndex: atual,
      height: w * 9 / 16 + 60,
      contentPadding: padding,
      itemBuilder: (context, i) => Opacity(
        opacity: i == atual ? 0.55 : 1, // a aula aberta fica apagada
        child: _PlexCard(item: curso.aulas[i], width: w),
      ),
    );
  }
}

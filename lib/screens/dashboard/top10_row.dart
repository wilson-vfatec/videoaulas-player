// videoaulas.online: fileira "Top 10 mais assistidos" (estilo Netflix, com numeros grandes vazados).
// O ranking e calculado na VPS (videoaulas-top10.py) e publicado em /top10.json.

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';

/// Os 5 ultimos videos assistidos pelo usuario (vistos ou em andamento), do mais recente ao mais antigo.
final top10Provider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  try {
    final api = ref.read(jellyApiProvider);
    final r = await api.api.usersUserIdItemsGet(
      userId: api.account?.id,
      recursive: true,
      includeItemTypes: [BaseItemKind.episode, BaseItemKind.movie],
      sortBy: [ItemSortBy.dateplayed],
      sortOrder: [SortOrder.descending],
      limit: 15,
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    final items = r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
    return items.where((e) => e.userData.lastPlayed != null).take(5).toList();
  } catch (_) {
    return [];
  }
});

class Top10Row extends ConsumerWidget {
  final EdgeInsets padding;
  const Top10Row({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(top10Provider).value ?? [];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HorizontalList<ItemBaseModel>(
        label: 'Últimos 5 vídeos assistidos',
        items: items,
        height: 170,
        contentPadding: padding,
        itemBuilder: (context, i) => _Top10Card(position: i + 1, item: items[i]),
      ),
    );
  }
}

class _Top10Card extends ConsumerStatefulWidget {
  final int position;
  final ItemBaseModel item;
  const _Top10Card({required this.position, required this.item});

  @override
  ConsumerState<_Top10Card> createState() => _Top10CardState();
}

class _Top10CardState extends ConsumerState<_Top10Card> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const thumbW = 250.0;
    const thumbH = thumbW * 9 / 16;
    const numW = 120.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: () => widget.item.navigateTo(context, ref: ref),
        child: SizedBox(
          width: numW + thumbW - 40,
          height: 170,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomLeft,
            children: [
              // numero grande vazado, com contorno cinza degrade (estilo Netflix)
              Positioned(
                left: 0,
                bottom: -6,
                child: ShaderMask(
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF8A8F94), Color(0xFF3A3F43)],
                  ).createShader(r),
                  child: Text(
                    '${widget.position}',
                    style: TextStyle(
                      fontSize: 175,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -8,
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 4
                        ..color = Colors.white,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: numW - 40,
                bottom: 8,
                child: AnimatedScale(
                  scale: hover ? 1.06 : 1.0,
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

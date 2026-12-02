// videoaulas.online: fileira "Top 10 mais assistidos" (estilo Netflix, com numeros grandes vazados).
// O ranking e calculado na VPS (videoaulas-top10.py) e publicado em /top10.json.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';

final top10Provider = FutureProvider.autoDispose<List<ItemBaseModel>>((ref) async {
  try {
    final resp = await http.get(Uri.base.resolve('top10.json?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'));
    if (resp.statusCode != 200) return [];
    final ids = (jsonDecode(resp.body)['itens'] as List).cast<String>();
    if (ids.isEmpty) return [];
    final api = ref.read(jellyApiProvider);
    final r = await api.api.usersUserIdItemsGet(
      userId: api.account?.id,
      ids: ids,
      enableUserData: true,
      enableImageTypes: [ImageType.primary, ImageType.thumb],
      imageTypeLimit: 1,
    );
    final items = r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [];
    items.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
    return items;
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
        label: 'Top 10 mais assistidos',
        items: items,
        height: 150,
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
    const thumbW = 236.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: () => widget.item.navigateTo(context, ref: ref),
        child: SizedBox(
          width: 100 + thumbW,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // numero grande, so o contorno (como na Netflix)
              Positioned(
                left: 0,
                bottom: -18,
                child: Text(
                  '${widget.position}',
                  style: TextStyle(
                    fontSize: 150,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -12,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 3
                      ..color = const Color(0xFF6B7075),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 8,
                child: AnimatedScale(
                  scale: hover ? 1.06 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    width: thumbW,
                    height: thumbW * 9 / 16,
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
                            image: widget.item.images?.primary ?? widget.item.images?.thumb,
                            fit: BoxFit.cover,
                          ),
                          Align(
                            alignment: Alignment.bottomLeft,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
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

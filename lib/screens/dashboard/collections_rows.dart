// videoaulas.online: cada colecao (BoxSet do Jellyfin) vira uma fileira na pagina inicial.
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/api_provider.dart';
import 'package:fladder/screens/shared/media/poster_row.dart';

class ColecaoRow {
  final ItemBaseModel colecao;
  final List<ItemBaseModel> itens;
  const ColecaoRow(this.colecao, this.itens);
}

final colecoesProvider = FutureProvider.autoDispose<List<ColecaoRow>>((ref) async {
  try {
    final api = ref.read(jellyApiProvider);
    final uid = api.account?.id;
    final cols = await api.api.usersUserIdItemsGet(
      userId: uid,
      recursive: true,
      includeItemTypes: [BaseItemKind.boxset],
      sortBy: [ItemSortBy.sortname],
    );
    final lista = cols.body?.items ?? [];
    final rows = await Future.wait(lista.map((c) async {
      final r = await api.api.usersUserIdItemsGet(
        userId: uid,
        parentId: c.id,
        limit: 30,
        enableUserData: true,
        enableImageTypes: [ImageType.primary, ImageType.thumb],
        imageTypeLimit: 1,
      );
      return ColecaoRow(
        ItemBaseModel.fromBaseDto(c, ref),
        r.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList() ?? [],
      );
    }));
    return rows.where((r) => r.itens.isNotEmpty).toList();
  } catch (_) {
    return [];
  }
});

class ColecoesRows extends ConsumerWidget {
  final EdgeInsets padding;
  const ColecoesRows({required this.padding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(colecoesProvider).value ?? [];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows
          .map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: PosterRow(
                  contentPadding: padding,
                  label: r.colecao.name,
                  posters: r.itens,
                  onLabelClick: () => r.colecao.navigateTo(context, ref: ref),
                ),
              ))
          .toList(),
    );
  }
}

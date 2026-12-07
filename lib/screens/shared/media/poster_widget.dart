import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart' as jelly;
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/episode_model.dart';
import 'package:fladder/models/items/folder_model.dart';
import 'package:fladder/screens/materiais/materiais.dart' show contagemMateriaisProvider;
import 'package:fladder/models/items/album_model.dart';
import 'package:fladder/models/items/artist_model.dart';
import 'package:fladder/models/items/item_shared_models.dart';
import 'package:fladder/screens/shared/media/components/poster_image.dart';
import 'package:fladder/theme.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/focus_provider.dart';
import 'package:fladder/util/item_base_model/item_base_model_extensions.dart';
import 'package:fladder/util/item_base_model/play_item_helpers.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/shared/clickable_text.dart';
import 'package:fladder/widgets/shared/item_actions.dart';

class PosterWidget extends ConsumerWidget {
  final ItemBaseModel poster;
  final Widget? subTitle;
  final bool? selected;
  final int maxLines;
  final double? aspectRatio;
  final bool inlineTitle;
  final bool underTitle;
  final Set<ItemActions> excludeActions;
  final List<ItemAction> otherActions;
  final Function(String id, UserData? newData)? onUserDataChanged;
  final Function(ItemBaseModel newItem)? onItemUpdated;
  final Function(ItemBaseModel oldItem)? onItemRemoved;
  final Function(VoidCallback action, ItemBaseModel item)? onPressed;
  final List<jelly.ImageType>? imagePriority;
  final Function(bool focus)? onFocusChanged;
  final bool showSyncStatus;

  const PosterWidget({
    required this.poster,
    this.subTitle,
    this.maxLines = 3,
    this.selected,
    this.aspectRatio,
    this.inlineTitle = false,
    this.underTitle = true,
    this.excludeActions = const {},
    this.otherActions = const [],
    this.onUserDataChanged,
    this.onItemUpdated,
    this.onItemRemoved,
    this.onPressed,
    this.imagePriority,
    this.onFocusChanged,
    this.showSyncStatus = false,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opacity = 0.65;
    final subtitleClick = switch (poster) {
      AlbumModel album => () {
          album.parentBaseModel.navigateTo(context);
        },
      _ => null,
    };
    final ratio = aspectRatio ?? AdaptiveLayout.poster(context).ratio;
    // videoaulas.online: a proporcao vale so para a imagem (tela da aula inteira, sem corte);
    // o titulo fica abaixo, fora da imagem.
    final titleHeight = (!inlineTitle && underTitle && ratio > 1.2) ? 42.0 : 0.0;
    Widget sized(Widget child) => titleHeight == 0
        ? AspectRatio(aspectRatio: ratio, child: child)
        : LayoutBuilder(builder: (context, c) {
            if (c.hasBoundedHeight) {
              final imgH = (c.maxHeight - titleHeight).clamp(40.0, double.infinity);
              return SizedBox(width: imgH * ratio, height: c.maxHeight, child: child);
            }
            final w = c.maxWidth;
            return SizedBox(width: w, height: w / ratio + titleHeight, child: child);
          });
    return sized(
      Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
             PosterImage(
              poster: poster,
              selected: selected,
              playVideo: (value) async => await poster.play(context, ref),
              inlineTitle: inlineTitle,
              excludeActions: excludeActions,
              otherActions: otherActions,
              onUserDataChanged: (newData) => onUserDataChanged?.call(poster.id, newData),
              onItemRemoved: onItemRemoved,
              onItemUpdated: onItemUpdated,
              onPressed: onPressed,
              imagePriority: imagePriority,
              onFocusChanged: onFocusChanged,
              showSyncStatus: showSyncStatus,
             ),
             // videoaulas.online: subcolecao com material mostra "PDF N" na capa
             if (poster is FolderModel)
               Positioned(left: 6, top: 6, child: IgnorePointer(child: _SeloPdfs(id: poster.id))),
            ]),
          ),
          if (!inlineTitle && underTitle && (poster is EpisodeModel || titleHeight > 0))
            // videoaulas.online: como no Plex - nome da aula e, abaixo, o curso/duracao em cinza.
            // Altura fixa para todas as miniaturas da fileira ficarem do mesmo tamanho.
            ExcludeFocus(
              child: Container(
                height: titleHeight > 0 ? titleHeight : null,
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(poster.name,
                        maxLines: poster is FolderModel ? 2 : 1, // videoaulas.online: subcolecao com o nome inteiro
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w400)),
                    if (maxLines > 1 && poster is! FolderModel)
                      Text(
                          switch (poster) {
                            EpisodeModel e => e.seriesName ?? "",
                            _ => poster.subTextShort(context.localized) ?? poster.subText ?? "",
                          },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              )),
                  ],
                ),
              ),
            )
          else if (!inlineTitle && underTitle)
            ExcludeFocus(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: ClickableText(
                      onTap: AdaptiveLayout.inputDeviceOf(context) == InputDevice.pointer
                          ? () => switch (poster) {
                                ArtistModel artist => artist.navigateTo(context),
                                AlbumModel album => album.navigateTo(context),
                                _ => poster.parentBaseModel.navigateTo(context),
                              }
                          : null,
                      text: poster.title,
                      maxLines: poster is FolderModel ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500, fontSize: 14),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (subTitle != null) ...[
                        Flexible(
                          child: subTitle!,
                        ),
                      ],
                      if (poster.subText?.isNotEmpty ?? false)
                        Flexible(
                          child: ClickableText(
                            onTap: subtitleClick,
                            opacity: opacity,
                            text: poster.subText ?? "",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w400, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        )
                      else
                        Flexible(
                          child: ClickableText(
                            onTap: subtitleClick,
                            opacity: opacity,
                            text: poster.subTextShort(context.localized) ?? "",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w400, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                  Flexible(
                    child: ClickableText(
                      opacity: opacity,
                      text: poster.subText?.isNotEmpty ?? false ? poster.subTextShort(context.localized) ?? "" : "",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w400, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ].take(maxLines).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class PosterPlaceHolder extends StatelessWidget {
  final Function() onTap;
  final double aspectRatio;
  const PosterPlaceHolder({
    required this.onTap,
    required this.aspectRatio,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: FractionallySizedBox(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: FocusButton(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: FladderTheme.defaultShape.borderRadius,
              color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.1),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    const Icon(
                      IconsaxPlusLinear.more_square,
                      size: 46,
                    ),
                    Text(
                      context.localized.showMore,
                      style: Theme.of(context).textTheme.labelMedium,
                    )
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// videoaulas.online: quantos materiais (PDFs etc.) a subcolecao tem - o mesmo do botao Materiais
class _SeloPdfs extends ConsumerWidget {
  final String id;
  const _SeloPdfs({required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(contagemMateriaisProvider(id)).value ?? 0;
    if (n == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFD32F2F),
        borderRadius: BorderRadius.circular(5),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
        const Icon(Icons.picture_as_pdf_outlined, size: 14, color: Colors.white),
        Text('PDF $n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

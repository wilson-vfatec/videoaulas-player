import 'package:material_ui/material_ui.dart';
import 'package:fladder/screens/library_search/widgets/plex_library_home.dart';
import 'package:fladder/screens/materiais/anotacoes.dart';
import 'package:fladder/screens/materiais/materiais.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/items/movies_details_provider.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/screens/details_screens/components/media_stream_information.dart';
import 'package:fladder/screens/details_screens/components/overview_header.dart';
import 'package:fladder/screens/seerr/widgets/seerr_poster_row.dart';
import 'package:fladder/screens/shared/detail_scaffold.dart';
import 'package:fladder/screens/shared/media/chapter_row.dart';
import 'package:fladder/screens/shared/media/components/media_play_button.dart';
import 'package:fladder/screens/shared/media/expanding_text.dart';
import 'package:fladder/screens/shared/media/external_urls.dart';
import 'package:fladder/screens/shared/media/people_row.dart';
import 'package:fladder/screens/shared/media/poster_row.dart';
import 'package:fladder/screens/shared/media/special_features_row.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/item_base_model/item_base_model_extensions.dart';
import 'package:fladder/util/item_base_model/play_item_helpers.dart';
import 'package:fladder/util/list_padding.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/util/router_extension.dart';
import 'package:fladder/util/widget_extensions.dart';
import 'package:fladder/widgets/shared/item_actions.dart';
import 'package:fladder/widgets/shared/modal_bottom_sheet.dart';
import 'package:fladder/widgets/shared/selectable_icon_button.dart';

class MovieDetailScreen extends ConsumerStatefulWidget {
  final ItemBaseModel item;
  const MovieDetailScreen({required this.item, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<MovieDetailScreen> {
  MovieDetailsProvider get providerInstance => movieDetailsProvider(widget.item.id);

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(providerInstance);
    // videoaulas.online: curso da aula acima dos botoes (clicar abre o curso)
    final curso = ref.watch(cursoDaAulaProvider(widget.item.id)).value;
    final wrapAlignment =
        AdaptiveLayout.viewSizeOf(context) != ViewSize.phone ? WrapAlignment.start : WrapAlignment.center;

    return DetailScaffold(
      label: widget.item.name,
      item: details,
      actions: (context) => details?.generateActions(
        context,
        ref,
        exclude: {
          ItemActions.play,
          ItemActions.playFromStart,
          ItemActions.details,
        },
        onDeleteSuccesFully: (item) {
          if (context.mounted) {
            context.router.popBack();
          }
        },
      ),
      onRefresh: () async => await ref.read(providerInstance.notifier).fetchDetails(widget.item),
      backDrops: details?.images,
      content: (detailsContext, padding) => details != null
          ? [
              OverviewHeader(
                // videoaulas.online: mais baixo, para a fileira "Aulas do curso" aparecer sem rolar
                minHeight: MediaQuery.sizeOf(detailsContext).height * 0.52,
                name: details.name,
                image: details.images,
                padding: padding,
                mainButton: MediaPlayButton(
                  item: details,
                  onLongPressed: (restart) async {
                    await details.play(
                      detailsContext,
                      ref,
                      showPlaybackOption: true,
                      startPosition: restart ? Duration.zero : null,
                    );
                    ref.read(providerInstance.notifier).fetchDetails(widget.item);
                  },
                  onPressed: (restart) async {
                    await details.play(
                      detailsContext,
                      ref,
                      startPosition: restart ? Duration.zero : null,
                    );
                    ref.read(providerInstance.notifier).fetchDetails(widget.item);
                  },
                ),
                centerButtons: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: wrapAlignment,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SelectableIconButton(
                      onPressed: () async {
                        await ref.read(userProvider.notifier).setAsFavorite(!details.userData.isFavourite, details.id);
                      },
                      selected: details.userData.isFavourite,
                      selectedIcon: IconsaxPlusBold.star,
                      icon: IconsaxPlusLinear.star,
                      rotuloEmbaixo: details.userData.isFavourite ? 'Favorita' : 'Favoritar',
                    ),
                    SelectableIconButton(
                      onPressed: () async {
                        await ref.read(userProvider.notifier).markAsPlayed(!details.userData.played, details.id);
                      },
                      selected: details.userData.played,
                      selectedIcon: IconsaxPlusBold.tick_circle,
                      icon: IconsaxPlusLinear.tick_circle,
                      rotuloEmbaixo: details.userData.played ? 'Concluída' : 'Concluir',
                    ),
                    SelectableIconButton(
                      refreshOnEnd: false,
                      onPressed: () async {
                        await showBottomSheetPill(
                          context: detailsContext,
                          content: (context, scrollController) => ListView(
                            controller: scrollController,
                            shrinkWrap: true,
                            children:
                                details.generateActions(detailsContext, ref).listTileItems(context, useIcons: true),
                          ),
                        );
                      },
                      selected: false,
                      icon: IconsaxPlusLinear.more,
                      rotuloEmbaixo: 'Mais',
                    ),
                  ],
                ),
                originalTitle: details.originalTitle,
                // videoaulas.online: sem o ano (era so a data do arquivo); no lugar, o curso
                additionalLabels: [
                  if (curso?.view != null)
                    ActionChip(
                      avatar: const Icon(Icons.video_library_outlined, size: 18),
                      label: Text([curso!.nome, curso.pasta].where((e) => e.isNotEmpty).join('  ›  ')),
                      tooltip: 'Abrir o curso',
                      onPressed: () => curso.view!.navigateToView(context, ref: ref),
                    ),
                ],
                runTime: details.overview.runTime,
                genres: details.overview.genreItems,
                onGenreClicked: (genre) {
                  final itemViewId = details.parentId ?? "";
                  LibrarySearchRoute(
                    parentId: [itemViewId],
                    genres: {genre.name: true},
                  ).push(context);
                },
                studios: details.overview.studios,
                officialRating: details.overview.parentalRating,
                communityRating: details.overview.communityRating,
                mediaStreamHelper: details.mediaStreams.isNotEmpty
                    ? MediaStreamHelper(
                        mediaStream: details.mediaStreams,
                        onItemChanged: (changed) {
                          ref.read(providerInstance.notifier).setMediaStreamHelper(changed);
                        },
                      )
                    : null,
              ),
              if (details.overview.summary.isNotEmpty == true)
                ExpandingText(
                  text: details.overview.summary,
                ).padding(padding),
              if (details.chapters.isNotEmpty)
                ChapterRow(
                  chapters: details.chapters,
                  contentPadding: padding,
                  onPressed: (chapter) {
                    details.play(
                      detailsContext,
                      ref,
                      startPosition: chapter.startPosition,
                    );
                  },
                ),
              if (details.overview.people.isNotEmpty)
                PeopleRow(
                  people: details.overview.people,
                  contentPadding: padding,
                ),
              if (details.specialFeatures.isNotEmpty)
                SpecialFeaturesRow(
                    contentPadding: padding,
                    label: detailsContext.localized.specialFeature(details.specialFeatures.length),
                    specialFeatures: details.specialFeatures),
              Padding( // videoaulas.online: materiais da aula
                padding: padding,
                child: Align(alignment: Alignment.centerLeft, child: BotaoMateriais(itemId: details.id)),
              ),
              Padding( // videoaulas.online: anotacoes do aluno nesta aula
                padding: padding,
                child: ListaAnotacoes(
                  item: details.id,
                  aoAbrir: (a) => details.play(detailsContext, ref, startPosition: Duration(seconds: a.seg)),
                ),
              ),
              AulasDoCursoRow(itemId: details.id, padding: padding),
              if (false && details.related.isNotEmpty) // videoaulas.online: sem "Relacionados"
                PosterRow(
                  posters: details.related,
                  contentPadding: padding,
                  label: detailsContext.localized.related,
                ),
              if (details.seerrRecommended.isNotEmpty)
                SeerrPosterRow(
                  posters: details.seerrRecommended,
                  label: "${detailsContext.localized.discover} ${detailsContext.localized.recommended.toLowerCase()}",
                  contentPadding: padding,
                ),
              if (details.seerrRelated.isNotEmpty)
                SeerrPosterRow(
                  posters: details.seerrRelated,
                  label: "${detailsContext.localized.discover} ${detailsContext.localized.related.toLowerCase()}",
                  contentPadding: padding,
                ),
              if (details.overview.externalUrls?.isNotEmpty == true)
                Padding(
                  padding: padding,
                  child: ExternalUrlsRow(
                    urls: details.overview.externalUrls,
                  ),
                )
            ].addPadding(const EdgeInsets.symmetric(vertical: 16))
          : [],
    );
  }
}

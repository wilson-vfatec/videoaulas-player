import 'package:material_ui/material_ui.dart';

import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/collection_types.dart';
import 'package:fladder/models/items/playlist_model.dart';
import 'package:fladder/models/library_filters_model.dart';
import 'package:fladder/models/view_model.dart';
import 'package:fladder/providers/dashboard_mode_provider.dart';
import 'package:fladder/providers/library_filters_provider.dart';
import 'package:fladder/providers/playlist_provider.dart';
import 'package:fladder/providers/settings/client_settings_provider.dart';
import 'package:fladder/providers/views_provider.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:auto_route/auto_route.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/screens/materiais/materiais.dart';
import 'package:fladder/screens/settings/filters/filters_dialog_popup.dart';
import 'package:fladder/theme.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/color_extensions.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:fladder/widgets/navigation_scaffold/components/navigation_button.dart';
import 'package:fladder/widgets/navigation_scaffold/components/navigation_items.dart';
import 'package:fladder/widgets/shared/custom_tooltip.dart';
import 'package:fladder/widgets/shared/simple_overflow_widget.dart';

class SideNavigationButtons extends ConsumerWidget {
  const SideNavigationButtons({
    super.key,
    required this.largeBar,
    required this.destinations,
    required this.tooltipPosition,
    required this.currentIndex,
    required this.shouldExpand,
    this.useOverflow = true,
  });

  final bool largeBar;
  final List<DestinationModel> destinations;
  final TooltipPosition tooltipPosition;
  final int currentIndex;
  final bool shouldExpand;
  final bool useOverflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expandedSideBar = ref.watch(clientSettingsProvider.select((value) => value.expandSideBar));
    final views = ref.watch(viewsProvider.select((value) => value.views));
    final usePostersForLibrary = ref.watch(clientSettingsProvider.select((value) => value.usePosterForLibrary));
    final musicDashboard = ref.watch(musicDashboardModeProvider);
    final playLists = ref.watch(playlistProvider.select((value) => value.collections));

    final filters = ref.watch(libraryFiltersByKeyProvider(
      musicDashboard ? FilterSortKey.musicDashboard : FilterSortKey.sideBar,
    ));

    final Widget? cabecalhoVideoaulas = views.isEmpty ? null : LabelDivider(
          label: 'Videoaulas',
          shouldExpand: shouldExpand,
          recolhido: ref.watch(menuRecolhidoProvider('videoaulas')),
          aoAlternar: () => alternarMenuRecolhido(ref, 'videoaulas'),
          aoLado: const BotaoExpandirTudo('videoaulas'),
          // videoaulas.online: "..." para criar biblioteca a partir de uma pasta do NAS
          action: ref.watch(userProvider)?.policy?.isAdministrator == true
              ? PopupMenuButton<String>(
                  tooltip: 'Opções',
                  icon: const Icon(Icons.more_horiz, size: 18),
                  onSelected: (v) => v == 'novogrupo'
                      ? novoSubgrupo(context, ref, 'videoaulas', '')
                      : v == 'grupos'
                      ? gerenciarGrupos(context, ref,
                          secao: 'videoaulas',
                          titulo: 'Videoaulas',
                          itens: views
                              .where((x) => x.collectionType != CollectionType.playlists)
                              .map((x) => (x.id, x.name))
                              .toList())
                      : novaBiblioteca(context, ref, aoCriar: () => ref.read(viewsProvider.notifier).fetchViews()),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'nova',
                        child: ListTile(
                            dense: true, leading: Icon(Icons.create_new_folder_outlined), title: Text('Nova biblioteca…'))),
                    PopupMenuItem(
                        value: 'novogrupo',
                        child: ListTile(
                            dense: true, leading: Icon(Icons.create_new_folder_outlined), title: Text('Novo grupo…'))),
                    PopupMenuItem(
                        value: 'grupos',
                        child: ListTile(dense: true, leading: Icon(Icons.account_tree_outlined), title: Text('Grupos…'))),
                  ],
                )
              : null,
        );

    // videoaulas.online: com o menu aberto, o item Favoritos fica abaixo da busca das videoaulas
    final idxFavoritos = destinations.indexWhere((d) => d.route?.routeName == FavouritesRoute.name);
    final favoritosNaBusca = largeBar && useOverflow && shouldExpand && idxFavoritos >= 0 && !musicDashboard;
    // videoaulas.online: "Playlists" vai logo abaixo de Favoritos (fora da lista de colecoes)
    final viewPlaylists = favoritosNaBusca
        ? views.firstWhereOrNull((v) => v.collectionType == CollectionType.playlists)
        : null;

    // videoaulas.online: "Biblioteca" vira um grupo como "Videoaulas", com as pastas como subitens
    final idxBiblioteca = favoritosNaBusca ? destinations.indexWhere((d) => d.route?.routeName == LibraryRoute.name) : -1;
    final recBiblioteca = ref.watch(menuRecolhidoProvider('biblioteca'));
    final recVideoaulas = ref.watch(menuRecolhidoProvider('videoaulas'));
    final raizBiblioteca = ref.watch(bibliotecaRaizProvider);
    final buscandoBiblioteca = ref.watch(bibliotecaBuscaProvider).isNotEmpty; // na pesquisa nenhuma coleção fica marcada
    final colecoes = ref.watch(raizesProvider).value ?? const <RaizBib>[]; // sem a lista antiga fixa enquanto carrega
    final adminBib = ref.watch(userProvider)?.policy?.isAdministrator == true;
    Widget subitemBiblioteca(String raiz, String rotulo, IconData icone, IconData iconeSel,
        {double recuo = 14, bool colecao = false, String? nomeColecao}) {
      final sel = currentIndex == idxBiblioteca && raizBiblioteca == raiz && !buscandoBiblioteca;
      return Padding(
        padding: EdgeInsets.only(left: recuo),
        child: NavigationButton(
          label: rotulo,
          selected: sel,
          horizontal: true,
          expanded: shouldExpand,
          icon: Icon(icone, size: 20),
          selectedIcon: Icon(iconeSel, size: 20),
          // videoaulas.online: "⋯" da colecao (renomear, mudar de grupo, excluir) - so administrador
          trailing: colecao && adminBib ? acoesColecao(context, ref, RaizBib(raiz, nomeColecao ?? rotulo)) : const [],
          onPressed: () {
            ref.read(bibliotecaRaizProvider.notifier).state = raiz;
            ref.read(bibliotecaBuscaProvider.notifier).state = ''; // abrir uma colecao sai da pesquisa
            if (idxBiblioteca >= 0 && currentIndex != idxBiblioteca) destinations[idxBiblioteca].action?.call();
          },
        ),
      );
    }

    // videoaulas.online: colecoes de PDF ligadas a videoaulas ficam dentro delas ("PDF") e saem da Biblioteca do menu
    final vinculos = vinculosPdf(ref);
    final colPorPasta = {for (final r in colecoes) r.pasta: r};
    final pastasLigadas = {for (final l in vinculos.values) ...l};
    final pdfsLigados = <String, List<Widget>>{
      for (final e in vinculos.entries)
        e.key: [
          for (final p in e.value.where(colPorPasta.containsKey))
            subitemBiblioteca(p, e.value.length == 1 ? 'PDF' : 'PDF · ${colPorPasta[p]!.nome}',
                Icons.picture_as_pdf_outlined, Icons.picture_as_pdf,
                recuo: 0, colecao: true, nomeColecao: colPorPasta[p]!.nome),
        ],
    };
    final pastaItemLigado = <String, (String, Widget)>{
      for (final v in views)
        if (pdfsLigados[v.id]?.isNotEmpty == true)
          v.id: (
            v.name,
            ViewNavigationItem(
              view: v,
              rotulo: 'Videoaulas',
              expandedSideBar: expandedSideBar,
              usePostersForLibrary: usePostersForLibrary,
              shouldExpand: shouldExpand,
              toolTipPosition: tooltipPosition,
            ),
          ),
    };

    final itensVideoaulas = views
        .where((v) => v != viewPlaylists)
        .map((view) => ViewNavigationItem(
              view: view,
              expandedSideBar: expandedSideBar,
              usePostersForLibrary: usePostersForLibrary,
              shouldExpand: shouldExpand,
              toolTipPosition: tooltipPosition,
            ))
        .toList();

    final List<Widget> navItems = [
      if (filters.isNotEmpty)
        LabelDivider(
          label: context.localized.filter(2),
          action: AdaptiveLayout.inputDeviceOf(context) != InputDevice.dPad
              ? IconButton(
                  onPressed: () => showFiltersDialogue(context),
                  icon: const Icon(IconsaxPlusLinear.arrow_right_3, size: 16),
                  tooltip: context.localized.applyFilter,
                  visualDensity: VisualDensity.compact,
                )
              : null,
          shouldExpand: shouldExpand,
        ),
      ...filters.map(
        (filter) {
          final viewsInFilter = views.where((view) => filter.ids.contains(view.id)).toList();
          return FilterNavigationItem(
            views: viewsInFilter,
            filter: filter,
            expandedSideBar: expandedSideBar,
            usePostersForLibrary: usePostersForLibrary,
            shouldExpand: shouldExpand,
            toolTipPosition: tooltipPosition,
          );
        },
      ),
      if (musicDashboard) ...[
        ...buildMusicDashboardNavItems(
          context,
          views,
          playLists,
          shouldExpand,
          ref,
        )
      ] else ...[
        ...(shouldExpand && useOverflow
            ? menuAgrupado(ref, 'videoaulas', itensVideoaulas.map((w) => (w.view.id, w as Widget)).toList(),
                pdfs: pdfsLigados, pastaItem: pastaItemLigado)
            : itensVideoaulas)
      ]
    ];

    final overFlowItems = [
      ...filters,
      ...(musicDashboard
          ? [...MusicLibraryItem.fromViews(context, views, expandedSideBar, ref), ...playLists.keys]
          : views),
    ];

    return Column(
      mainAxisAlignment: !largeBar ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        ...destinations.mapIndexed(
          (index, destination) => favoritosNaBusca && (index == idxFavoritos || index == idxBiblioteca)
              ? const SizedBox.shrink()
              : CustomTooltip(
            tooltipContent: expandedSideBar
                ? null
                : Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        destination.label,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
            position: tooltipPosition,
            child: destination.toNavigationButton(
              currentIndex == index,
              true,
              navFocusNode: index == 0,
              shouldExpand,
            ),
          ),
        ),
        if (largeBar) ...[
          // videoaulas.online: lateral expandida mostra todas as bibliotecas com barra de rolagem (como no Plex)
          if (useOverflow && shouldExpand) ...[
            // videoaulas.online: Biblioteca, Videoaulas, busca e cursos numa area so com rolagem
            // (em tela baixa a lista de cursos ficava sem altura e o menu nao rolava)
            Expanded(
              child: _ScrollableNavItems(
                antes: [
                  if (idxBiblioteca >= 0) ...[
                    LabelDivider(
                      label: 'Biblioteca',
                      shouldExpand: shouldExpand,
                      recolhido: recBiblioteca,
                      aoAlternar: () => alternarMenuRecolhido(ref, 'biblioteca'),
                      aoLado: const BotaoExpandirTudo('biblioteca'),
                      // videoaulas.online: "..." para adicionar, renomear, ordenar e tirar colecoes (so admin)
                      action: adminBib ? menuColecoes(context, ref) : null,
                    ),
                    if (!recBiblioteca) ...[
                      // pesquisa indexada no texto dos PDFs: abre a Biblioteca com os resultados
                      CampoBuscaBiblioteca(abrirBiblioteca: () {
                        if (currentIndex != idxBiblioteca) destinations[idxBiblioteca].action?.call();
                      }),
                      subitemBiblioteca(bibliotecaFavoritos, 'Favoritos', Icons.star_border, Icons.star),
                      // videoaulas.online: colecoes em arvore pelos grupos do menu ("⋯" > Grupos…)
                      ...menuAgrupado(
                        ref,
                        'biblioteca',
                        colecoes
                            .where((r) => !pastasLigadas.contains(r.pasta))
                            .map((r) => (
                                  r.pasta,
                                  subitemBiblioteca(r.pasta, r.nome, Icons.folder_outlined, Icons.folder, recuo: 0, colecao: true)
                                ))
                            .toList(),
                        selecionados: {if (currentIndex == idxBiblioteca && !buscandoBiblioteca) raizBiblioteca},
                      ).map((w) => Padding(padding: const EdgeInsets.only(left: 14), child: w)),
                    ],
                    const SizedBox(height: 6),
                  ],
                  if (cabecalhoVideoaulas != null) cabecalhoVideoaulas,
                ],
                children: recVideoaulas && cabecalhoVideoaulas != null ? const [] : navItems,
                itensBusca: itensVideoaulas,
                comBusca: !(recVideoaulas && cabecalhoVideoaulas != null),
                // videoaulas.online: "Favoritos" (aulas marcadas com o coracao) e Playlists logo abaixo da busca
                abaixoDaBusca: favoritosNaBusca
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          destinations[idxFavoritos].toNavigationButton(currentIndex == idxFavoritos, true, shouldExpand),
                          if (viewPlaylists != null)
                            ViewNavigationItem(
                              view: viewPlaylists,
                              expandedSideBar: expandedSideBar,
                              usePostersForLibrary: usePostersForLibrary,
                              shouldExpand: shouldExpand,
                              toolTipPosition: tooltipPosition,
                            ),
                        ],
                      )
                    : null,
              ),
            ),
          ]
          else if (useOverflow)
            Flexible(
              child: SimpleOverflowWidget(
                axis: Axis.vertical,
                isCountable: (child) {
                  return child is FilterNavigationItem ||
                      child is ViewNavigationItem ||
                      child is CombinedViewNavigationItem;
                },
                children: navItems,
                overflowBuilder: (remainingCount) => CustomTooltip(
                  tooltipContent: expandedSideBar
                      ? null
                      : Container(
                          decoration: BoxDecoration(
                            borderRadius: FladderTheme.smallShape.borderRadius,
                            color: Theme.of(context).colorScheme.surface,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              context.localized.moreOptions,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ),
                  position: tooltipPosition,
                  child: PopupMenuButton(
                    iconColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
                    padding: EdgeInsets.zero,
                    tooltip: "",
                    icon: ExcludeFocus(
                      child: NavigationButton(
                        label: context.localized.other,
                        selectedIcon: const Icon(IconsaxPlusLinear.arrow_square_down),
                        icon: const Icon(IconsaxPlusLinear.arrow_square_down),
                        expanded: shouldExpand,
                        customIcon: usePostersForLibrary
                            ? ClipRRect(
                                borderRadius: FladderTheme.smallShape.borderRadius,
                                child: const SizedBox.square(
                                  dimension: 50,
                                  child: Card(
                                    child: Icon(IconsaxPlusLinear.arrow_square_down),
                                  ),
                                ),
                              )
                            : null,
                        horizontal: true,
                      ),
                    ),
                    itemBuilder: (context) => overFlowItems.sublist(overFlowItems.length - remainingCount).map(
                      (e) {
                        if (e is ViewModel) {
                          return PopupMenuItem(
                            onTap: () => e.navigateToView(context),
                            child: Row(
                              spacing: 8,
                              children: [
                                usePostersForLibrary
                                    ? e.createIcon(context, selected: false)
                                    : Icon(e.collectionType.iconOutlined),
                                Text(e.name),
                              ],
                            ),
                          );
                        } else if (e is LibraryFiltersModel) {
                          return PopupMenuItem(
                            onTap: () => e.navigateTo(context),
                            child: Row(
                              spacing: 8,
                              children: [
                                e.createIcon(
                                      context,
                                      usePostersForLibrary: usePostersForLibrary,
                                      expandedSideBar: false,
                                      selected: false,
                                      views: views,
                                    ) ??
                                    const Icon(IconsaxPlusLinear.document_filter),
                                Text(e.name),
                              ],
                            ),
                          );
                        } else if (e is PlaylistModel) {
                          final derivePosterColor =
                              ref.watch(clientSettingsProvider.select((value) => value.dynamicPosterColors));
                          final backgroundColor = derivePosterColor
                              ? e.name.toColor.harmonizeWith(Theme.of(context).colorScheme.surface)
                              : Theme.of(context).colorScheme.surface;
                          return PopupMenuItem(
                            onTap: () => e.navigateTo(context),
                            child: Row(
                              spacing: 8,
                              children: [
                                e.iconWidget(
                                  context,
                                  usePoster: usePostersForLibrary,
                                  backgroundColor: backgroundColor,
                                ),
                                Text(e.name),
                              ],
                            ),
                          );
                        } else if (e is MusicLibraryItem) {
                          return PopupMenuItem(
                            onTap: () => e.onTap(),
                            child: Row(
                              spacing: 8,
                              children: [
                                e.icon,
                                Text(e.label),
                              ],
                            ),
                          );
                        }
                        return const PopupMenuItem(
                          onTap: null,
                          child: SizedBox.shrink(),
                        );
                      },
                    ).toList(),
                  ),
                ),
              ),
            )
          else
            ...navItems,
        ]
      ],
    );
  }
}

class _ScrollableNavItems extends StatefulWidget {
  final List<Widget> children;
  final bool comBusca;
  final Widget? abaixoDaBusca;
  final List<Widget> antes;
  // videoaulas.online: com os cursos em grupos, a pesquisa procura na lista sem grupos
  final List<ViewNavigationItem> itensBusca;
  const _ScrollableNavItems(
      {required this.children,
      this.comBusca = false,
      this.abaixoDaBusca,
      this.antes = const [],
      this.itensBusca = const []});

  @override
  State<_ScrollableNavItems> createState() => _ScrollableNavItemsState();
}

class _ScrollableNavItemsState extends State<_ScrollableNavItems> {
  final controller = ScrollController();
  String busca = '';
  final campo = TextEditingController();

  @override
  void dispose() {
    campo.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final itens = busca.isEmpty
        ? widget.children
        : widget.itensBusca.where((w) => w.view.name.toLowerCase().contains(busca.toLowerCase())).toList();
    // busca, Favoritos e Playlists rolam junto com a lista (tudo numa area so)
    final campoBusca = Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 4, 8),
      child: TextField(
        controller: campo,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Pesquisar nas videoaulas…',
          hintStyle: const TextStyle(fontSize: 13),
          prefixIcon: const Icon(Icons.search, size: 18),
          isDense: true,
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
        ),
        onChanged: (v) => setState(() => busca = v.trim()),
        // Enter: pesquisa indexada nas aulas (nome, curso, modulo, pasta) e no texto dos PDFs
        onSubmitted: (v) {
          if (v.trim().isEmpty) return;
          final router = context.router;
          campo.clear(); // o menu volta inteiro (antes ficava filtrado, quase vazio)
          setState(() => busca = '');
          abrirBuscaVideos(context, v.trim(), (id) => router.push(DetailsRoute(id: id)));
        },
      ),
    );
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.only(right: 10, bottom: 8),
        children: [
          ...widget.antes,
          if (widget.comBusca) campoBusca,
          if (widget.comBusca && widget.abaixoDaBusca != null) widget.abaixoDaBusca!,
          ...itens,
        ],
      ),
    );
  }
}

class LabelDivider extends StatelessWidget {
  final String label;
  final Widget? action;
  final bool shouldExpand;
  // videoaulas.online: grupo do menu com seta de expandir/recolher
  final bool recolhido;
  final VoidCallback? aoAlternar;
  final Widget? aoLado; // videoaulas.online: botao Expandir/Recolher tudo logo depois do nome

  const LabelDivider({
    this.aoLado,
    required this.label,
    this.action,
    required this.shouldExpand,
    this.recolhido = false,
    this.aoAlternar,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    // videoaulas.online: cabecalho da secao no mesmo padrao das pastas (seta a esquerda, linha inteira clicavel);
    // "Expandir/Recolher tudo" e "..." ficam a direita (pedido do usuario em 06/12/2026: estava estranho)
    final cs = Theme.of(context).colorScheme;
    final cor = cs.onSurface.withValues(alpha: 0.75);
    final texto = Text(label.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: cor, fontWeight: FontWeight.w700, letterSpacing: 1.1));
    if (!shouldExpand) {
      return const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider());
    }
    final cabeca = Row(children: [
      if (aoAlternar != null) ...[
        AnimatedRotation(
          turns: recolhido ? 0 : 0.25,
          duration: const Duration(milliseconds: 150),
          child: Icon(Icons.chevron_right, size: 20, color: cor),
        ),
        const SizedBox(width: 4),
      ],
      texto,
      const SizedBox(width: 10),
      const Expanded(child: Divider()),
    ]);
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 4, bottom: 2),
      child: Row(children: [
        Expanded(
          child: aoAlternar == null
              ? Padding(padding: const EdgeInsets.only(left: 4), child: cabeca)
              : Tooltip(
                  message: recolhido ? 'Mostrar $label' : 'Esconder $label',
                  waitDuration: const Duration(milliseconds: 600),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: aoAlternar,
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: cabeca),
                  ),
                ),
        ),
        if (aoLado != null && !recolhido) aoLado!, // so com a secao aberta
        if (action != null) action!,
      ]),
    );
  }
}

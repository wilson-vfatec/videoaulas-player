import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/screens/materiais/anotacoes.dart';
import 'package:fladder/screens/materiais/materiais.dart';
import 'package:fladder/models/settings/client_settings_model.dart';
import 'package:fladder/providers/settings/client_settings_provider.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/providers/auth_provider.dart';
import 'package:fladder/routes/auto_router.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/adaptive_fab.dart';
import 'package:fladder/widgets/navigation_scaffold/components/background_image.dart';
import 'package:fladder/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:fladder/widgets/navigation_scaffold/components/navigation_body.dart';
import 'package:fladder/widgets/navigation_scaffold/components/settings_user_icon.dart';
import 'package:fladder/widgets/navigation_scaffold/components/side_navigation_buttons.dart';
import 'package:fladder/widgets/shared/custom_tooltip.dart';
import 'package:fladder/screens/shared/fladder_logo.dart';

final navBarNode = FocusNode();

class SideNavigationRail extends ConsumerWidget {
  final int currentIndex;
  final List<DestinationModel> destinations;
  final String currentLocation;
  final Widget child;
  final GlobalKey<ScaffoldState> scaffoldKey;
  const SideNavigationRail({
    required this.currentIndex,
    required this.destinations,
    required this.currentLocation,
    required this.child,
    required this.scaffoldKey,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textDirection = Directionality.of(context);
    final isRtl = textDirection == TextDirection.rtl;
    final expandedSideBar = ref.watch(clientSettingsProvider.select((value) => value.expandSideBar));

    final expandedWidth = 270.0;

    final padding = MediaQuery.paddingOf(context);
    final directionalPadding = EdgeInsetsDirectional.fromSTEB(
      padding.left,
      padding.top,
      padding.right,
      padding.bottom,
    );
    final startInset = directionalPadding.resolve(textDirection).left;
    final tooltipPosition = isRtl ? TooltipPosition.left : TooltipPosition.right;

    final largeBar = AdaptiveLayout.layoutModeOf(context) != LayoutMode.single;
    final fullyExpanded = largeBar ? expandedSideBar : false;
    final shouldExpand = fullyExpanded;
    final isDesktop = AdaptiveLayout.of(context).isDesktop;

    final railPadding = directionalPadding
        .copyWith(
          start: startInset,
          end: 0,
          top: isDesktop ? directionalPadding.top : null,
        )
        .resolve(textDirection);
    final collapsedWidth = 90.0 + startInset;

    final fullScreenChildRoute = fullScreenRoutes.contains(context.router.current.name);

    final hasOverlay = AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual ||
        homeRoutes.any((element) => element.name.contains(context.router.current.name));

    final useBlurredBackground = ref.watch(clientSettingsProvider.select(
          (value) => value.backgroundImage == BackgroundType.blurred && value.enableBlurEffects,
        )) &&
        !topBarNoBlurRoutes.contains(context.router.current.name);

    final blurWidth = (shouldExpand ? expandedWidth : collapsedWidth); // videoaulas.online: fundo solido

    final surfaceColor = Theme.of(context).colorScheme.surface;

    final topBar = AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: fullScreenChildRoute
          ? const SizedBox(width: double.infinity)
          : _PlexTopBar(
              onMenu: !largeBar
                  ? () => scaffoldKey.currentState?.openDrawer()
                  : () => ref
                      .read(clientSettingsProvider.notifier)
                      .update((state) => state.copyWith(expandSideBar: !state.expandSideBar)),
              searchFallback: actionButton(context),
            ),
    );

    return Column(
      children: [
        topBar,
        Expanded(
          child: Stack(
      children: [
        AdaptiveLayout(
          data: AdaptiveLayout.of(context).copyWith(
            // -0.1 offset to fix single visible pixel line
            sideBarWidth: (fullyExpanded ? expandedWidth : collapsedWidth) - 0.1,
          ),
          child: child,
        ),
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: RepaintBoundary(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: !fullScreenChildRoute ? 1 : 0,
                child: IgnorePointer(
                  child: Container(
                    width: blurWidth,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: isRtl ? Alignment.centerRight : Alignment.centerLeft,
                        end: isRtl ? Alignment.centerLeft : Alignment.centerRight,
                        colors: [
                          surfaceColor.withAlpha(255),
                          surfaceColor.withAlpha(255),
                        ],
                      ),
                    ),
                    child: false && useBlurredBackground
                        ? ShaderMask(
                            shaderCallback: (bounds) {
                              return LinearGradient(
                                begin: isRtl ? Alignment.centerRight : Alignment.centerLeft,
                                end: isRtl ? Alignment.centerLeft : Alignment.centerRight,
                                colors: [
                                  Colors.white.withAlpha(255),
                                  Colors.white.withAlpha(175),
                                  Colors.white.withAlpha(0),
                                ],
                              ).createShader(
                                Rect.fromLTRB(0, 0, blurWidth, bounds.height),
                              );
                            },
                            blendMode: BlendMode.dstIn,
                            child: const BackgroundImage(),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: FocusTraversalGroup(
              policy: _RailTraversalPolicy(),
              child: IgnorePointer(
                ignoring: !hasOverlay || fullScreenChildRoute,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: !fullScreenChildRoute ? 1 : 0,
                  child: SizedBox(
                    width: shouldExpand ? expandedWidth : collapsedWidth,
                    child: Padding(
                      key: const Key('navigation_rail'),
                      padding: railPadding,
                      child: Column(
                        spacing: 2,
                        children: [
                          if (!largeBar || !expandedSideBar)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                              child: actionButton(context).normal,
                            ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: SideNavigationButtons(
                              largeBar: largeBar,
                              destinations: destinations,
                              tooltipPosition: tooltipPosition,
                              currentIndex: currentIndex,
                              shouldExpand: shouldExpand,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
          ),
        ),
      ],
    );
  }

  AdaptiveFab actionButton(BuildContext context) {
    return ((currentIndex >= 0 && currentIndex < destinations.length)
            ? destinations[currentIndex].floatingActionButton
            : null) ??
        AdaptiveFab(
          context: context,
          title: context.localized.search,
          key: const Key("Search"),
          onPressed: () => abrirBuscaGeral(context),
          child: const Icon(IconsaxPlusLinear.search_normal_1),
        );
  }
}

class _PlexTopBar extends StatelessWidget {
  final VoidCallback onMenu;
  final AdaptiveFab searchFallback;
  const _PlexTopBar({required this.onMenu, required this.searchFallback});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    return Container(
      height: 56,
      color: const Color(0xFF141618),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Menu',
            onPressed: onMenu,
            icon: Icon(Icons.menu_rounded, color: cs.onSurface),
          ),
          const SizedBox(width: 6),
          const _VideoaulasBrand(),
          // videoaulas.online: o "voltar" fica no titulo de cada tela (curso, playlist, detalhes)
          const SizedBox(width: 20),
          SizedBox(width: (width * 0.34).clamp(200.0, 480.0), child: _PlexSearchPill(fallback: searchFallback)),
          const Spacer(),
          IconButton(
            tooltip: 'Minhas anotações',
            onPressed: () => abrirMinhasAnotacoes(context),
            icon: Icon(Icons.edit_note_rounded, color: cs.onSurface, size: 28),
          ),
          // videoaulas.online: configuracoes (engrenagem) e usuario no canto superior direito
          IconButton(
            tooltip: context.localized.settings,
            onPressed: () => context.router.push(const ClientSettingsRoute()),
            icon: Icon(Icons.settings_outlined, color: cs.onSurface, size: 24),
          ),
          const SizedBox(width: 4),
          // videoaulas.online: menu do usuario (Configuracoes / Sair)
          const _MenuUsuario(),
          const SizedBox(width: 4),
          Consumer(
            builder: (context, ref, _) => TextButton.icon(
              onPressed: () => _sair(context, ref),
              icon: Icon(Icons.logout_rounded, size: 18, color: cs.onSurface),
              label: Text('Sair', style: TextStyle(color: cs.onSurface)),
            ),
          ),
          const SizedBox(width: 8),
          // videoaulas.online: no aplicativo de desktop (janela sem barra de titulo), botao minimizar
          if (_ehDesktop)
            IconButton(
              tooltip: 'Minimizar',
              onPressed: () => windowManager.minimize(),
              icon: Icon(Icons.minimize_rounded, color: cs.onSurface, size: 22),
            ),
        ],
      ),
    );
  }
}

bool get _ehDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

Future<void> _sair(BuildContext context, WidgetRef ref) async {
  final user = ref.read(userProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Sair do videoaulas.online?'),
      content: Text('Você vai precisar entrar de novo com o usuário ${user?.name ?? ''}.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sair')),
      ],
    ),
  );
  if (ok == true) {
    await ref.read(authProvider.notifier).logOutUser();
    if (context.mounted) context.router.replaceAll([LoginRoute()]);
  }
}

class _MenuUsuario extends ConsumerWidget {
  const _MenuUsuario();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    return PopupMenuButton<String>(
      tooltip: user?.name ?? 'Usuário',
      offset: const Offset(0, 48),
      onSelected: (v) async {
        switch (v) {
          case 'config':
            context.router.push(const SettingsRoute());
          case 'sair':
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Sair do videoaulas.online?'),
                content: Text('Você vai precisar entrar de novo com o usuário ${user?.name ?? ''}.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sair')),
                ],
              ),
            );
            if (ok == true) {
              await ref.read(authProvider.notifier).logOutUser();
              if (context.mounted) context.router.replaceAll([LoginRoute()]);
            }
        }
      },
      itemBuilder: (c) => [
        PopupMenuItem(
          enabled: false,
          child: Text(user?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        const PopupMenuItem(
          value: 'config',
          child: ListTile(leading: Icon(Icons.settings_outlined), title: Text('Configurações'), dense: true),
        ),
        const PopupMenuItem(
          value: 'sair',
          child: ListTile(leading: Icon(Icons.logout_rounded), title: Text('Sair'), dense: true),
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.all(6),
        child: ExcludeFocusTraversal(child: SizedBox.square(dimension: 34, child: SettingsUserIcon())),
      ),
    );
  }
}

class _VideoaulasBrand extends StatelessWidget {
  const _VideoaulasBrand();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // clicar na marca volta para o Dashboard
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => context.router.navigate(const DashboardRoute()),
        child: _marca(cs),
      ),
    );
  }

  Widget _marca(ColorScheme cs) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const VideoaulasIcon(size: 28),
        const SizedBox(width: 8),
        Text.rich(
            TextSpan(children: [
              TextSpan(text: 'videoaulas', style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700)),
              TextSpan(text: '.online', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700)),
            ]),
          style: const TextStyle(fontSize: 17),
        ),
      ],
    );
  }
}

/// Caixa de busca larga e arredondada, no estilo do Plex.
class _PlexSearchPill extends StatelessWidget {
  final AdaptiveFab fallback;
  const _PlexSearchPill({required this.fallback});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Material(
        color: cs.surfaceContainerHigh,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abrirBuscaGeral(context),
          child: SizedBox(
            height: 36,
            child: Row(
              children: [
                const SizedBox(width: 14),
                Icon(IconsaxPlusLinear.search_normal_1, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Buscar',
                      overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailTraversalPolicy extends ReadingOrderTraversalPolicy {
  _RailTraversalPolicy();

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final isRtl = Directionality.of(currentNode.context!) == TextDirection.rtl;
    final toMainDirection = isRtl ? TraversalDirection.left : TraversalDirection.right;
    final awayFromMainDirection = isRtl ? TraversalDirection.right : TraversalDirection.left;

    if (direction == awayFromMainDirection) {
      return false;
    }
    if (direction == toMainDirection) {
      if (lastMainFocus != null && _isLaidOut(lastMainFocus!)) {
        lastMainFocus!.requestFocus();
        return true;
      } else {
        return super.inDirection(currentNode, direction);
      }
    }
    if (direction == TraversalDirection.up || direction == TraversalDirection.down) {
      final scope = currentNode.enclosingScope;
      if (scope == null) {
        return false;
      }

      final candidates = scope.traversalDescendants
          .where((n) => n.canRequestFocus && FocusTraversalGroup.maybeOfNode(n) == this && _isLaidOut(n))
          .toList();

      if (candidates.isEmpty) return false;

      final sorted = sortDescendants(candidates, currentNode).toList();

      var index = sorted.indexOf(currentNode);
      if (index == -1) {
        index = direction == TraversalDirection.down ? -1 : sorted.length;
      }

      final nextIndex = direction == TraversalDirection.down ? index + 1 : index - 1;

      if (nextIndex < 0 || nextIndex >= sorted.length) {
        return true;
      }

      requestFocusCallback(sorted[nextIndex]);
      return true;
    }
    return super.inDirection(currentNode, direction);
  }
}

bool _isLaidOut(FocusNode node) {
  final ro = node.context?.findRenderObject();
  return ro is RenderBox && ro.hasSize;
}

bool isNodeInCurrentRoute(FocusNode node) {
  if (!node.canRequestFocus) return false;
  if (node.context == null) return false;

  final nearestScope = FocusScope.of(node.context!);
  return nearestScope.hasFocus || nearestScope.isFirstFocus;
}

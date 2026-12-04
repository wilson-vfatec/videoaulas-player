import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/models/view_model.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/screens/materiais/materiais.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:fladder/widgets/navigation_scaffold/components/navigation_button.dart';
import 'package:fladder/widgets/navigation_scaffold/components/settings_user_icon.dart';
import 'package:fladder/widgets/navigation_scaffold/components/side_navigation_buttons.dart';
import 'package:fladder/widgets/shared/custom_tooltip.dart';

class NestedNavigationDrawer extends ConsumerWidget {
  final bool isExpanded;
  final Function(bool expanded) toggleExpanded;
  final List<DestinationModel> destinations;
  final List<ViewModel> views;
  final String currentLocation;
  final int currentIndex;
  const NestedNavigationDrawer({
    this.isExpanded = false,
    required this.toggleExpanded,
    required this.destinations,
    required this.views,
    required this.currentLocation,
    required this.currentIndex,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // videoaulas.online: no celular a gaveta usa o mesmo menu do computador (secoes Biblioteca e
    // Videoaulas com grupos/pastas recolhidas, busca, Favoritos) em vez da lista solta de colecoes
    ref.listen(bibliotecaRaizProvider, (_, __) => toggleExpanded(false)); // abriu uma colecao: fecha a gaveta
    final topo = MediaQuery.of(context).padding.top;
    return Drawer(
      key: const Key('navigation_drawer'),
      backgroundColor: isExpanded ? Colors.transparent : null,
      surfaceTintColor: isExpanded ? Colors.transparent : null,
      child: Padding(
        padding: EdgeInsets.only(top: topo + (AdaptiveLayout.of(context).isDesktop || kIsWeb ? 8 : 16), bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.localized.navigation,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => toggleExpanded(false),
                    icon: const Icon(IconsaxPlusLinear.sidebar_left),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SideNavigationButtons(
                  largeBar: true,
                  destinations: destinations,
                  tooltipPosition: TooltipPosition.right,
                  currentIndex: currentIndex,
                  shouldExpand: true,
                  useOverflow: true,
                ),
              ),
            ),
            const Divider(indent: 28, endIndent: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: NavigationButton(
                label: context.localized.settings,
                selected: currentLocation.contains(const SettingsRoute().routeName),
                selectedIcon: const Icon(IconsaxPlusBold.setting_3),
                horizontal: true,
                expanded: true,
                icon: const SizedBox.shrink(),
                customIcon:
                    const ExcludeFocusTraversal(child: SizedBox.square(dimension: 40, child: SettingsUserIcon())),
                onPressed: () {
                  if (AdaptiveLayout.layoutModeOf(context) == LayoutMode.single) {
                    context.router.push(const SettingsRoute());
                  } else {
                    context.router.push(const ClientSettingsRoute());
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

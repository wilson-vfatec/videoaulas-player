import 'package:material_ui/material_ui.dart';
import 'package:fladder/screens/materiais/materiais.dart' show menuDeToque;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/side_navigation_bar.dart';
import 'package:fladder/widgets/shared/item_actions.dart';
import 'package:fladder/widgets/shared/texto_com_dica.dart';

class NavigationButton extends ConsumerStatefulWidget {
  final String? label;
  final Widget selectedIcon;
  final Widget icon;
  final Widget? badge;
  final bool navFocusNode;
  final bool horizontal;
  final bool expanded;
  final bool rotuloEmbaixo; // videoaulas.online: barra de baixo do celular, com o nome sob o icone
  final Function()? onPressed;
  final Function()? onLongPress;
  final Function(TapDownDetails details)? onSecondaryTapDown;
  final List<ItemAction> trailing;
  final Widget? customIcon;
  final bool selected;
  final Duration duration;
  const NavigationButton({
    required this.label,
    required this.selectedIcon,
    required this.icon,
    this.badge,
    this.navFocusNode = false,
    this.horizontal = false,
    this.expanded = false,
    this.rotuloEmbaixo = false,
    this.onPressed,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.customIcon,
    this.selected = false,
    this.trailing = const [],
    this.duration = const Duration(milliseconds: 125),
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _NavigationButtonState();
}

class _NavigationButtonState extends ConsumerState<NavigationButton> {
  bool onHover = false;
  bool hasFocus = false;
  @override
  Widget build(BuildContext context) {
    // videoaulas.online: estilo Plex - item selecionado em ambar, sem fundo preenchido
    final foreGroundColor = widget.selected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85);
    final isFocused = onHover || hasFocus;

    final backgroundColor = Theme.of(context).colorScheme.onSurface.withAlpha(isFocused ? 18 : 0);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.horizontal ? 6 : 0),
      child: InkWell(
        focusNode: widget.navFocusNode ? navBarNode : null,
        onHover: (value) => setState(() => onHover = value),
        onFocusChange: (value) => setState(() => hasFocus = value),
        onTap: widget.onPressed,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: widget.duration,
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              width: 2.0,
              strokeAlign: BorderSide.strokeAlignInside,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: hasFocus ? 1 : 0),
            ),
          ),
          child: DefaultTextStyle(
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: foreGroundColor, fontSize: 14, fontWeight: FontWeight.w400, fontFamily: 'OpenSans', letterSpacing: 0.1) ??
                TextStyle(color: foreGroundColor),
            child: IconTheme(
              data: IconThemeData(
                color: foreGroundColor,
                size: 20,
              ),
              child: ExcludeFocusTraversal(
                child: widget.horizontal
                    ? Padding(
                        padding: widget.customIcon != null
                            ? EdgeInsetsGeometry.zero
                            : EdgeInsets.symmetric(vertical: menuDeToque(context) ? 8 : 2, horizontal: 10), // videoaulas.online: compacto no PC, alto no celular
                        child: SizedBox(
                          height: widget.customIcon != null ? 60 : (menuDeToque(context) ? 30 : 24),
                          child: Row(
                            spacing: 4,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                height: widget.selected ? 16 : 0,
                                margin: const EdgeInsets.only(top: 1.5),
                                width: 6,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: widget.selected && !widget.expanded ? 1 : 0),
                                ),
                              ),
                              widget.customIcon ??
                                  Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      AnimatedSwitcher(
                                        duration: widget.duration,
                                        child: widget.selected ? widget.selectedIcon : widget.icon,
                                      ),
                                      if (widget.badge != null && !widget.expanded)
                                        Transform.translate(
                                          offset: const Offset(8, -8),
                                          child: widget.badge,
                                        ),
                                    ],
                                  ),
                              const SizedBox(width: 6),
                              if (widget.horizontal && widget.expanded) ...[
                                if (widget.label != null)
                                  Expanded(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(minWidth: 80),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            // videoaulas.online: nome cortado mostra o nome completo ao passar o mouse
                                            child: TextoComDica(widget.label!),
                                          ),
                                          if (widget.badge != null) widget.badge!,
                                        ],
                                      ),
                                    ),
                                  ),
                                if (widget.trailing.isNotEmpty && onHover)
                                  PopupMenuButton(
                                    tooltip: context.localized.options,
                                    iconColor: foreGroundColor,
                                    iconSize: 18,
                                    itemBuilder: (context) => widget.trailing.popupMenuItems(useIcons: true),
                                  )
                              ],
                            ],
                          ),
                        ),
                      )
                    : Padding(
                        padding: widget.customIcon != null ? EdgeInsetsGeometry.zero : const EdgeInsets.all(8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              spacing: 8,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                widget.customIcon ??
                                    Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        AnimatedSwitcher(
                                          duration: widget.duration,
                                          child: widget.selected ? widget.selectedIcon : widget.icon,
                                        ),
                                        if (widget.badge != null && !widget.expanded)
                                          Transform.translate(
                                            offset: const Offset(8, -8),
                                            child: widget.badge,
                                          ),
                                      ],
                                    ),
                                if (widget.label != null && widget.horizontal && widget.expanded)
                                  Flexible(child: Text(widget.label!))
                              ],
                            ),
                            if (widget.rotuloEmbaixo)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  widget.label ?? '',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                                  ),
                                ),
                              )
                            else
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: EdgeInsets.only(top: widget.selected ? 4 : 0),
                              height: widget.selected ? 6 : 0,
                              width: widget.selected ? 14 : 0,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: Theme.of(context).colorScheme.primary.withValues(alpha: widget.selected ? 1 : 0),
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
    );
  }
}

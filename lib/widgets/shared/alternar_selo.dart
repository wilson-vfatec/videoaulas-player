import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/item_shared_models.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/util/refresh_state.dart';

/// videoaulas.online: selo do cartao (✓ assistida / ★ favorito) clicavel - um clique desmarca
/// (pedido do usuario em 07/12/2026).
enum SeloTipo { assistido, favorito }

class AlternarSelo extends ConsumerStatefulWidget {
  final ItemBaseModel item;
  final SeloTipo tipo;
  final Widget child;
  final void Function(UserData? novo)? aoMudar;
  const AlternarSelo({required this.item, required this.tipo, required this.child, this.aoMudar, super.key});

  @override
  ConsumerState<AlternarSelo> createState() => _AlternarSeloState();
}

class _AlternarSeloState extends ConsumerState<AlternarSelo> {
  bool _ocupado = false;

  Future<void> _alternar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final u = ref.read(userProvider.notifier);
      final id = widget.item.id;
      final r = widget.tipo == SeloTipo.assistido
          ? await u.markAsPlayed(!widget.item.userData.played, id)
          : await u.setAsFavorite(!widget.item.userData.isFavourite, id);
      widget.aoMudar?.call(r?.body);
      if (mounted) context.refreshData();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dica = widget.tipo == SeloTipo.assistido
        ? (widget.item.userData.played ? 'Desmarcar como assistida' : 'Marcar como assistida')
        : (widget.item.userData.isFavourite ? 'Tirar dos favoritos' : 'Marcar como favorito');
    return Tooltip(
      message: dica,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _alternar,
          child: AnimatedOpacity(
            opacity: _ocupado ? 0.4 : 1,
            duration: const Duration(milliseconds: 150),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

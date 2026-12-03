import 'package:material_ui/material_ui.dart';

import 'package:fladder/widgets/shared/custom_tooltip.dart';

/// videoaulas.online: texto de uma linha com "…"; quando o texto nao cabe, passar o mouse mostra o nome
/// completo num balao preto a direita (como os menus do Windows/Claude).
class TextoComDica extends StatelessWidget {
  final String texto;
  final TextStyle? style;

  /// distancia do fim do texto ate a borda direita do item do menu (o "⋯" fica nesse espaco)
  final double distancia;
  const TextoComDica(this.texto, {this.style, this.distancia = 54, super.key});

  @override
  Widget build(BuildContext context) {
    final estilo = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(builder: (context, c) {
      final t = Text(texto, style: style, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false);
      if (!c.hasBoundedWidth) return t;
      final tp = TextPainter(
        text: TextSpan(text: texto, style: estilo),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      final cortado = tp.didExceedMaxLines;
      tp.dispose();
      if (!cortado) return t;
      return CustomTooltip(
        position: TooltipPosition.right,
        offset: distancia,
        showDelay: const Duration(milliseconds: 350),
        tooltipContent: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF111111),
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: Text(
            texto,
            style: const TextStyle(
                color: Colors.white, fontSize: 13, height: 1.35, fontWeight: FontWeight.w400, decoration: TextDecoration.none),
          ),
        ),
        child: t,
      );
    });
  }
}

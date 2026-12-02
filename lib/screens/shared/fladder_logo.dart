import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// videoaulas.online: marca no lugar do logo do Fladder.
class FladderLogo extends ConsumerWidget {
  final double size;
  const FladderLogo({this.size = 34, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Hero(
      tag: "Fladder_Logo_Tag",
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            VideoaulasIcon(size: size * 1.5),
            SizedBox(width: size * 0.4),
            Flexible(
              child: Text.rich(
                TextSpan(children: const [
                  TextSpan(text: 'videoaulas', style: TextStyle(color: Color(0xFFECECEC))),
                  TextSpan(text: '.online', style: TextStyle(color: Color(0xFFE5A00D))),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, letterSpacing: -0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icone: quadrado grafite, triangulo de play ambar e barra de progresso.
class VideoaulasIcon extends StatelessWidget {
  final double size;
  const VideoaulasIcon({this.size = 48, super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: _IconPainter()));
}

class _IconPainter extends CustomPainter {
  // Icone: "tela" ambar arredondada com play grafite e barrinha de progresso - legivel no fundo escuro
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final tela = RRect.fromLTRBR(0, w * 0.06, w, w * 0.94, Radius.circular(w * 0.2));
    canvas.drawRRect(
      tela,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF5B82E), Color(0xFFE5A00D), Color(0xFFCC8A00)],
        ).createShader(Offset.zero & s),
    );
    final escuro = Paint()..color = const Color(0xFF1F2326);
    final play = Path()
      ..moveTo(w * 0.38, w * 0.26)
      ..lineTo(w * 0.70, w * 0.46)
      ..lineTo(w * 0.38, w * 0.66)
      ..close();
    canvas.drawPath(
        play,
        escuro
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.fill);
    canvas.drawPath(
        play,
        Paint()
          ..color = const Color(0xFF1F2326)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.06
          ..strokeJoin = StrokeJoin.round);
    final y = w * 0.78;
    canvas.drawRRect(RRect.fromLTRBR(w * 0.18, y, w * 0.82, y + w * 0.05, Radius.circular(w * 0.03)),
        Paint()..color = const Color(0x661F2326));
    canvas.drawRRect(RRect.fromLTRBR(w * 0.18, y, w * 0.52, y + w * 0.05, Radius.circular(w * 0.03)), escuro);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

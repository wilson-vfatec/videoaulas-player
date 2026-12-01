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
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final bg = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(w * 0.22));
    canvas.drawRRect(bg, Paint()..color = const Color(0xFF1F2326));
    canvas.drawRRect(
        bg,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.02
          ..color = Colors.white.withAlpha(28));
    final amber = Paint()..color = const Color(0xFFE5A00D);
    final play = Path()
      ..moveTo(w * 0.38, w * 0.24)
      ..lineTo(w * 0.72, w * 0.45)
      ..lineTo(w * 0.38, w * 0.66)
      ..close();
    canvas.drawPath(play, amber);
    final track = RRect.fromLTRBR(w * 0.2, w * 0.76, w * 0.8, w * 0.82, Radius.circular(w * 0.03));
    canvas.drawRRect(track, Paint()..color = const Color(0xFF3A3F43));
    canvas.drawRRect(RRect.fromLTRBR(w * 0.2, w * 0.76, w * 0.55, w * 0.82, Radius.circular(w * 0.03)), amber);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

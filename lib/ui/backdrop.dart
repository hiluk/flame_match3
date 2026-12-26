import 'package:flutter/material.dart';

import '../skins/skin.dart';

/// Фон во весь экран, под сценой.
class Backdrop extends StatelessWidget {
  const Backdrop(this.skin, {super.key});

  final Skin skin;

  @override
  Widget build(BuildContext context) => switch (skin) {
    Skin.soft => _glows(const Color(0xFFEDE6FB), const [
      (Alignment.topLeft, Color(0xFFFFE3D6)),
      (Alignment.bottomRight, Color(0xFFCFE3FF)),
    ]),
    Skin.glass => _glows(const Color(0xFF0C0D14), const [
      (Alignment(-0.9, -1), Color(0x805B3DFF)),
      (Alignment(1, -0.1), Color(0x4D00C596)),
      (Alignment(-0.8, 1), Color(0x59FF2D6B)),
    ]),
    Skin.flat => _glows(const Color(0xFFF6F1E7), const []),
    Skin.paper => const CustomPaint(
      painter: _PaperHills(),
      child: SizedBox.expand(),
    ),
  };

  static Widget _glows(Color base, List<(Alignment, Color)> glows) =>
      ColoredBox(
        color: base,
        child: glows.fold<Widget>(
          const SizedBox.expand(),
          (child, glow) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: glow.$1,
                radius: 1.2,
                colors: [glow.$2, glow.$2.withAlpha(0)],
              ),
            ),
            child: child,
          ),
        ),
      );
}

/// Слои бумаги внизу экрана.
class _PaperHills extends CustomPainter {
  const _PaperHills();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF3E8783),
    );
    canvas.translate(0, size.height - 460);
    canvas.scale(size.width / 1600, 460 / 500);
    for (final (color, left, x1, y1, x2, y2, right) in const [
      (Color(0xFF2F7574), 120.0, 400.0, 0.0, 800.0, 200.0, 60.0),
      (Color(0xFF255F62), 260.0, 500.0, 130.0, 1000.0, 320.0, 200.0),
      (Color(0xFF1B4A50), 390.0, 400.0, 310.0, 1100.0, 440.0, 340.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(0, left)
          ..cubicTo(x1, y1, x2, y2, 1600, right)
          ..lineTo(1600, 500)
          ..lineTo(0, 500)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_PaperHills oldDelegate) => false;
}

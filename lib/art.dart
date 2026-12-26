import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flutter/material.dart';

import 'skin.dart';

const cellSize = 52.0;

/// Плитка фишки на листе шире клетки: в неё входит тень.
const gemTile = 64.0;

/// Картинки втрое крупнее, чем на сцене, и без сглаживания рябят.
Paint smoothPaint() => Paint()..filterQuality = FilterQuality.medium;

class Picture extends SpriteComponent {
  Picture(
    Skin skin,
    String name, {
    required super.position,
    required super.size,
    super.anchor,
    super.priority,
  }) : super(sprite: skin.sprite(name), paint: smoothPaint());
}

class Label extends TextComponent {
  Label(
    Skin skin,
    String text,
    Vector2 position, {
    double fontSize = 12,
    Color? color,
    bool bold = false,
    super.anchor = Anchor.center,
  }) : super(
         text: text,
         position: position,
         textRenderer: skin.text(fontSize, color: color, bold: bold),
       );
}

class PillButton extends PositionComponent with TapCallbacks {
  PillButton(
    this.skin,
    this.label, {
    required super.position,
    required this.onPressed,
  }) : _normal = skin.sprite('button_normal'),
       _pressed = skin.sprite('button_pressed'),
       super(size: Vector2(220, 60));

  final Skin skin;
  final String label;
  final VoidCallback onPressed;
  final Sprite _normal, _pressed;
  bool _down = false;

  @override
  Future<void> onLoad() async => add(
    Label(
      skin,
      label,
      size / 2,
      fontSize: 16,
      color: skin.buttonInk,
      bold: true,
    ),
  );

  @override
  void onTapDown(TapDownEvent event) => _down = true;

  @override
  void onTapCancel(TapCancelEvent event) => _down = false;

  @override
  void onTapUp(TapUpEvent event) => onPressed();

  @override
  void render(Canvas canvas) => (_down ? _pressed : _normal).render(
    canvas,
    // Поля картинки заняты тенью.
    position: Vector2.all(-28),
    size: Vector2(276, 116),
    overridePaint: smoothPaint(),
  );
}

/// Затемнение под окном, с запасом на широкие и высокие экраны.
class Veil extends RectangleComponent {
  Veil(Skin skin)
    : super(
        position: Vector2.all(-3000),
        size: Vector2.all(7000),
        paint: Paint()..color = skin.veil,
      );
}

/// Белое окно с полями под тень: видимая часть 320×330 от точки (40, 190).
Picture window(Skin skin) => Picture(
  skin,
  'window',
  position: Vector2(-52, 98),
  size: Vector2(504, 514),
);

/// Появление с лёгким перелётом. Масштаб до него должен быть нулевым.
Effect popIn({double delay = 0}) => ScaleEffect.to(
  Vector2.all(1),
  EffectController(duration: 0.3, startDelay: delay, curve: Curves.easeOutBack),
);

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

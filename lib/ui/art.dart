import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flutter/material.dart';

import '../skins/skin.dart';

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

/// Надпись-кнопка с полем для пальца.
class TextLink extends PositionComponent with TapCallbacks {
  TextLink(
    this.label, {
    required Vector2 center,
    required this.onPressed,
    Vector2? size,
  }) : super(
         position: center,
         size: size ?? Vector2(200, 38),
         anchor: Anchor.center,
       );

  final Label label;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() async => add(label..position = size / 2);

  @override
  void onTapUp(TapUpEvent event) => onPressed();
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

/// Затемнение, которое не пропускает касания и свайпы к полю.
class Shade extends Veil with TapCallbacks, DragCallbacks {
  Shade(super.skin, {required this.onPressed});

  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

/// Не пропускает касания внутри окна: они его не закрывают.
class Shield extends PositionComponent with TapCallbacks, DragCallbacks {
  Shield() : super(position: Vector2(40, 190), size: Vector2(320, 330));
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

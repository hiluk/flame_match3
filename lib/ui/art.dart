import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/flame.dart';
import 'package:flutter/material.dart';
import 'package:match3_rules/match3_rules.dart';

import 'drawing.dart';
import 'theme.dart';

const _pictures = ['bolt', 'pieces', 'star', 'star_empty'];

/// Поля картинок заняты тенью: на рисунок приходится 100 частей из 112.
const _shadowScale = 1.12;

/// Загружает картинки в общий кеш, остальное берёт их оттуда.
Future<void> loadArt() =>
    Flame.images.loadAll([for (final picture in _pictures) '$picture.webp']);

Sprite _sprite(String name) => Sprite(Flame.images.fromCache('$name.webp'));

/// Картинки втрое крупнее, чем на сцене, и без сглаживания рябят.
Paint smoothPaint() => Paint()..filterQuality = FilterQuality.medium;

/// Бумажная фигурка: столбцы листа по порядку [GemColor], строки — обычная
/// и бонусы.
class Piece extends SpriteComponent {
  Piece(
    GemColor color, {
    Bonus? bonus,
    required double side,
    super.position,
    super.scale,
    super.priority,
    super.children,
  }) : super(
         sprite: Sprite(
           Flame.images.fromCache('pieces.webp'),
           srcPosition: Vector2(
             color.index * _tile,
             (bonus == null ? 0 : bonus.index + 1) * _tile,
           ),
           srcSize: Vector2.all(_tile),
         ),
         size: Vector2.all(side * _shadowScale),
         anchor: Anchor.center,
         paint: smoothPaint(),
       );

  static const _tile = 176.0;
}

class Star extends SpriteComponent {
  Star({required bool isEarned, required double side, required super.position})
    : super(
        sprite: _sprite(isEarned ? 'star' : 'star_empty'),
        size: Vector2.all(side * _shadowScale),
        anchor: Anchor.center,
        paint: smoothPaint(),
      );
}

class Bolt extends SpriteComponent {
  Bolt({required super.position, required super.size})
    : super(sprite: _sprite('bolt'), paint: smoothPaint());
}

class Label extends TextComponent {
  Label(
    String text,
    Vector2 position, {
    double size = 15,
    FontWeight weight = FontWeight.w500,
    Color color = Palette.ink,
    super.anchor = Anchor.center,
  }) : super(
         text: text,
         position: position,
         textRenderer: textPaint(size, weight: weight, color: color),
       );
}

/// Значок, который ничего не отвечает на касания.
class DrawnIcon extends PositionComponent {
  DrawnIcon(
    this.draw, {
    required double side,
    required super.position,
    super.anchor = Anchor.center,
  }) : super(size: Vector2.all(side));

  final DrawIcon draw;

  @override
  void render(Canvas canvas) => draw(canvas, width);
}

/// Лист бумаги под окном или карточкой.
class Sheet extends PositionComponent {
  Sheet({
    required super.position,
    required super.size,
    this.color = Palette.paper,
    this.fold = 0,
    super.children,
  });

  final Color color;
  final double fold;

  @override
  void render(Canvas canvas) =>
      drawSheet(canvas, size.toSize(), color: color, fold: fold);
}

/// Красная главная кнопка или светлая второстепенная.
class SheetButton extends PositionComponent with TapCallbacks {
  SheetButton(
    String label, {
    required super.position,
    required double width,
    required this.onPressed,
    this.isPrimary = true,
  }) : super(size: Vector2(width, isPrimary ? 60 : 48)) {
    add(
      Label(
        label,
        size / 2,
        size: isPrimary ? 20 : 16,
        weight: isPrimary ? FontWeight.w700 : FontWeight.w600,
        color: isPrimary ? Colors.white : Palette.ink,
      ),
    );
  }

  final bool isPrimary;
  final VoidCallback onPressed;
  bool _isDown = false;

  @override
  void onTapDown(TapDownEvent event) => _isDown = true;

  @override
  void onTapCancel(TapCancelEvent event) => _isDown = false;

  @override
  void onTapUp(TapUpEvent event) {
    _isDown = false;
    onPressed();
  }

  @override
  void render(Canvas canvas) {
    final color = isPrimary ? Palette.red : Palette.soft;
    drawSheet(
      canvas,
      size.toSize(),
      color: _isDown ? Color.lerp(color, Palette.ink, 0.15)! : color,
      isRaised: !_isDown,
    );
  }
}

/// Кнопка-значок с полем для пальца.
class IconTap extends PositionComponent with TapCallbacks {
  IconTap(DrawIcon draw, {required Vector2 center, required this.onPressed})
    : super(
        position: center,
        size: Vector2.all(48),
        anchor: Anchor.center,
        children: [DrawnIcon(draw, side: 24, position: Vector2.all(24))],
      );

  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

/// Кнопка под полем: значок и подпись. Кнопки делят ширину поровну.
class NavButton extends PositionComponent with TapCallbacks {
  NavButton(
    String label, {
    required int index,
    required int count,
    required DrawIcon draw,
    required this.onPressed,
  }) : super(
         position: Vector2(20 + _row / count * index, 620),
         size: Vector2(_row / count, 68),
       ) {
    addAll([
      DrawnIcon(draw, side: 24, position: Vector2(width / 2, 24)),
      Label(label, Vector2(width / 2, 52), size: 13),
    ]);
  }

  static const _row = 360.0;

  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

/// Не пропускает касания и свайпы к тому, что под ним, с запасом на широкие
/// и высокие экраны.
class Shield extends PositionComponent with TapCallbacks, DragCallbacks {
  Shield() : super(position: Vector2.all(-3000), size: Vector2.all(7000));
}

/// Затемнение под окном.
class Veil extends Shield {
  @override
  void render(Canvas canvas) =>
      canvas.drawRect(size.toRect(), Paint()..color = Palette.veil);
}

/// Появление с лёгким перелётом.
void popIn(PositionComponent target, {double delay = 0}) => target
  ..scale = Vector2.zero()
  ..add(
    ScaleEffect.to(
      Vector2.all(1),
      EffectController(
        duration: 0.3,
        startDelay: delay,
        curve: Curves.easeOutBack,
      ),
      // Если один долгий кадр накрыл и задержку, и появление, Flame
      // завершает эффект, не применив его.
      onComplete: () => target.scale = Vector2.all(1),
    ),
  );

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/flame.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import 'match3.dart';

const cellSize = 52.0;

/// Плитка фишки на листе шире клетки: в неё входит тень.
const gemTile = 64.0;

const _ink = Color(0xFF2B2350);
const _names = [
  'balls',
  'beam',
  'board',
  'bolt',
  'button_normal',
  'button_pressed',
  'chain_x2',
  'chain_x3',
  'charge_fill',
  'charge_track',
  'gems',
  'moves',
  'progress_fill',
  'progress_track',
  'sound_off',
  'sound_on',
  'star_empty',
  'star_full',
  'window',
];

/// Загружает картинки в общий кеш. Остальные функции берут их уже оттуда.
Future<void> loadArt() =>
    Flame.images.loadAll([for (final name in _names) '$name.webp']);

Sprite artSprite(String name) => Sprite(Flame.images.fromCache('$name.webp'));

/// Лист фишек: столбцы по порядку [GemColor], строки — обычная и бонусы.
Sprite gemSprite(GemColor color, Bonus? bonus) => _tile(
  'gems',
  column: color.index,
  row: bonus == null ? 0 : bonus.index + 1,
  side: 192,
);

Sprite ballSprite(GemColor color) =>
    _tile('balls', column: color.index, row: 0, side: 48);

Sprite _tile(
  String name, {
  required int column,
  required int row,
  required double side,
}) => Sprite(
  Flame.images.fromCache('$name.webp'),
  srcPosition: Vector2(column * side, row * side),
  srcSize: Vector2.all(side),
);

/// Картинки втрое крупнее, чем на сцене, и без сглаживания рябят.
Paint smoothPaint() => Paint()..filterQuality = FilterQuality.medium;

class Picture extends SpriteComponent {
  Picture(
    String name, {
    required super.position,
    required super.size,
    super.anchor,
    super.priority,
  }) : super(sprite: artSprite(name), paint: smoothPaint());
}

TextPaint inkText(double size, {Color color = _ink, bool bold = false}) =>
    TextPaint(
      style: TextStyle(
        fontFamily: 'Unbounded',
        fontSize: size,
        color: color,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      ),
    );

/// Надпись поверх фишек: белая обводка отделяет её от любого цвета.
TextPaint outlinedText(double size) => TextPaint(
  style: TextStyle(
    fontFamily: 'Unbounded',
    fontSize: size,
    color: _ink,
    fontWeight: FontWeight.w700,
    shadows: [
      for (final offset in const [
        Offset(2, 0),
        Offset(-2, 0),
        Offset(0, 2),
        Offset(0, -2),
        Offset(1.4, 1.4),
        Offset(-1.4, 1.4),
        Offset(1.4, -1.4),
        Offset(-1.4, -1.4),
      ])
        Shadow(color: Colors.white, offset: offset),
    ],
  ),
);

class Label extends TextComponent {
  Label(
    String text,
    Vector2 position, {
    double fontSize = 12,
    Color color = _ink,
    bool bold = false,
    super.anchor = Anchor.center,
  }) : super(
         text: text,
         position: position,
         textRenderer: inkText(fontSize, color: color, bold: bold),
       );
}

/// Появление с лёгким перелётом. Масштаб до него должен быть нулевым.
Effect popIn({double delay = 0}) => ScaleEffect.to(
  Vector2.all(1),
  EffectController(duration: 0.3, startDelay: delay, curve: Curves.easeOutBack),
);

/// Фон во весь экран, под сценой.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: Color(0xFFEDE6FB),
      gradient: RadialGradient(
        center: Alignment.topLeft,
        radius: 1.2,
        colors: [Color(0xFFFFE3D6), Color(0xFFEDE6FB)],
      ),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.bottomRight,
          radius: 1.2,
          colors: [Color(0xFFCFE3FF), Color(0x00CFE3FF)],
        ),
      ),
      child: SizedBox.expand(),
    ),
  );
}

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/levels.dart';

import '../skins/skin.dart';
import '../ui/art.dart';

/// Кнопка экрана уровней под полем.
class LevelsButton extends PositionComponent with TapCallbacks {
  LevelsButton(this.skin, {required this.onPressed})
    : super(position: Vector2(116, 642), size: Vector2(92, 48));

  final Skin skin;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() async => add(
    Label(
      skin,
      'Уровни',
      Vector2(32, 24),
      fontSize: 13,
      anchor: Anchor.centerLeft,
    ),
  );

  @override
  void onTapUp(TapUpEvent event) => onPressed();

  /// Четыре плитки.
  @override
  void render(Canvas canvas) {
    final paint = Paint()..color = skin.ink;
    for (final (x, y) in const [
      (5.0, 13.0),
      (17.0, 13.0),
      (5.0, 25.0),
      (17.0, 25.0),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 10, 10),
          const Radius.circular(3),
        ),
        paint,
      );
    }
  }
}

/// Окно с уровнями и партией на рекорд.
class LevelPicker extends PositionComponent {
  LevelPicker(
    this.skin, {
    required this.stars,
    required this.current,
    required this.onSelect,
  }) : super(size: Vector2(400, 700), priority: 20);

  final Skin skin;

  /// Звёзды открытых ранее уровней. Следующий за ними тоже открыт.
  final List<int> stars;

  /// Уровень, который сейчас на поле. Null — партия на рекорд.
  final int? current;
  final void Function(int? level) onSelect;

  static const _columns = 5;

  @override
  Future<void> onLoad() => addAll([
    Shade(skin, onPressed: removeFromParent),
    window(skin),
    Shield(),
    Label(
      skin,
      'Уровни',
      Vector2(64, 222),
      fontSize: 18,
      color: skin.windowInk,
      bold: true,
      anchor: Anchor.centerLeft,
    ),
    TextLink(
      Label(skin, '×', Vector2.zero(), fontSize: 24, color: skin.windowInk),
      center: Vector2(330, 222),
      size: Vector2.all(48),
      onPressed: removeFromParent,
    ),
    for (var level = 0; level < levels.length; level++)
      LevelTile(
        skin,
        level,
        stars: level < stars.length ? stars[level] : 0,
        isOpen: level <= stars.length,
        isCurrent: level == current,
        position: Vector2(
          53 + 60.0 * (level % _columns),
          254 + 76.0 * (level ~/ _columns),
        ),
        onPressed: () => _select(level),
      ),
    PillButton(
      skin,
      'На рекорд',
      position: Vector2(90, 430),
      onPressed: () => _select(null),
    ),
  ]);

  void _select(int? level) {
    removeFromParent();
    onSelect(level);
  }
}

/// Номер уровня и его звёзды. Закрытый уровень бледный и не нажимается.
class LevelTile extends PositionComponent with TapCallbacks {
  LevelTile(
    this.skin,
    this.level, {
    required this.stars,
    required this.isOpen,
    required this.isCurrent,
    required super.position,
    required this.onPressed,
  }) : super(size: Vector2(54, 68));

  final Skin skin;
  final int level, stars;
  final bool isOpen, isCurrent;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() => addAll([
    Label(
      skin,
      '${level + 1}',
      Vector2(27, isOpen ? 25 : 34),
      fontSize: 20,
      color: isOpen ? skin.windowInk : skin.windowInk.withAlpha(90),
      bold: true,
    ),
    if (isOpen)
      for (var i = 0; i < 3; i++)
        Picture(
          skin,
          i < stars ? 'star_full' : 'star_empty',
          position: Vector2(11 + 16.0 * i, 52),
          size: Vector2.all(20),
          anchor: Anchor.center,
        ),
  ]);

  @override
  void onTapUp(TapUpEvent event) {
    if (isOpen) onPressed();
  }

  @override
  void render(Canvas canvas) {
    final tile = RRect.fromRectAndRadius(
      size.toRect(),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      tile,
      Paint()..color = skin.windowInk.withAlpha(isOpen ? 28 : 12),
    );
    if (!isCurrent) return;
    canvas.drawRRect(
      tile.deflate(1),
      Paint()
        ..color = skin.windowInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }
}

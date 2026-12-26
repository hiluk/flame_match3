import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/foundation.dart';

import '../skins/skin.dart';
import '../ui/art.dart';

/// Кнопка таблицы лидеров под полем.
class LeaderboardButton extends PositionComponent with TapCallbacks {
  LeaderboardButton(this.skin, {required this.onPressed})
    : super(position: Vector2(210, 642), size: Vector2(108, 48));

  final Skin skin;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() => addAll([
    Picture(
      skin,
      'star_full',
      position: Vector2(18, 24),
      size: Vector2.all(38),
      anchor: Anchor.center,
    ),
    Label(
      skin,
      'Лидеры',
      Vector2(40, 24),
      fontSize: 13,
      anchor: Anchor.centerLeft,
    ),
  ]);

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

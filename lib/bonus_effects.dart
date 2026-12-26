import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import 'art.dart';
import 'package:match3_rules/match3_rules.dart';
import 'skin.dart';

/// Две ракеты разлетаются от [cell] к краям поля и оставляют луч.
/// Координаты отсчитываются от угла поля.
List<Component> lineShot(Skin skin, Cell cell, Bonus bonus, GemColor color) {
  const board = cellSize * boardSize;
  final horizontal = bonus == Bonus.row;
  final center = Vector2(
    (cell.col + 0.5) * cellSize,
    (cell.row + 0.5) * cellSize,
  );
  final index = horizontal ? cell.col : cell.row;

  Component rocket({required bool forward}) {
    final cells = forward ? boardSize - index : index + 1;
    final path = cellSize * cells * (forward ? 1 : -1);
    // На картинках ракеты смотрят вправо и вверх, обратная — отражение.
    final flipped = horizontal ? !forward : forward;
    return SpriteComponent(
      sprite: skin.flight(color, bonus),
      position: center.clone(),
      size: Vector2.all(gemTile),
      scale: !flipped
          ? Vector2.all(1)
          : horizontal
          ? Vector2(-1, 1)
          : Vector2(1, -1),
      anchor: Anchor.center,
      priority: 3,
      paint: smoothPaint(),
      children: [
        MoveEffect.by(
          horizontal ? Vector2(path, 0) : Vector2(0, path),
          EffectController(duration: 0.12 + 0.04 * cells, curve: Curves.easeIn),
        ),
        RemoveEffect(delay: 0.12 + 0.04 * cells),
      ],
    );
  }

  return [
    rocket(forward: true),
    rocket(forward: false),
    Picture(
        skin,
        'beam',
        position: horizontal
            ? Vector2(board / 2, center.y)
            : Vector2(center.x, board / 2),
        size: Vector2(board, cellSize),
        anchor: Anchor.center,
        priority: 2,
      )
      ..angle = horizontal ? 0 : pi / 2
      ..scale = Vector2(0, 1)
      ..addAll([
        SequenceEffect([
          ScaleEffect.to(
            Vector2.all(1),
            EffectController(duration: 0.2, curve: Curves.easeOut),
          ),
          ScaleEffect.to(Vector2(1, 0), EffectController(duration: 0.24)),
        ]),
        RemoveEffect(delay: 0.45),
      ]),
  ];
}

/// Вспышка и расходящееся кольцо бомбы или заряда.
class Explosion extends PositionComponent {
  Explosion(Vector2 center, {required this.radius})
    : super(position: center, priority: 2);

  static const _duration = 0.45;

  final double radius;
  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= _duration) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final progress = min(1.0, _time / _duration);
    final reach = radius * Curves.easeOutCubic.transform(progress);
    if (reach == 0) return;
    final fade = 1 - progress;
    canvas.drawCircle(
      Offset.zero,
      reach,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.fromRGBO(255, 255, 255, fade),
            Color.fromRGBO(255, 201, 77, 0.8 * fade),
            const Color(0x00FFC94D),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: reach)),
    );
    canvas.drawCircle(
      Offset.zero,
      reach,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * fade
        ..color = Color.fromRGBO(124, 92, 245, 0.7 * fade),
    );
  }
}

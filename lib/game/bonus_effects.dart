import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/art.dart';
import 'board_geometry.dart';

/// Две ракеты разлетаются от [cell] к краям поля и оставляют луч.
/// Координаты отсчитываются от угла поля.
List<Component> lineShot(Cell cell, Bonus bonus, GemColor color) {
  final horizontal = bonus == Bonus.row;
  final center = cellCenter(cell.row, cell.col);
  final index = horizontal ? cell.col : cell.row;

  Component rocket({required bool forward}) {
    final cells = forward ? boardSize - index : index + 1;
    final path = cellSize * cells * (forward ? 1 : -1);
    // На картинках ракеты смотрят вправо и вверх, обратная — отражение.
    final flipped = horizontal ? !forward : forward;
    return Piece(
      color,
      bonus: bonus,
      side: pieceSide,
      position: center.clone(),
      scale: !flipped
          ? Vector2.all(1)
          : horizontal
          ? Vector2(-1, 1)
          : Vector2(1, -1),
      priority: 3,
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
    _Beam(
        horizontal
            ? Vector2(boardSide / 2, center.y)
            : Vector2(center.x, boardSide / 2),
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

/// Светлая полоса вдоль линии, края прозрачные.
class _Beam extends PositionComponent {
  _Beam(Vector2 center)
    : super(
        position: center,
        size: Vector2(boardSide, cellSize * 0.8),
        anchor: Anchor.center,
        priority: 2,
      );

  late final _paint = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x00FFFFFF), Color(0xE6FFFFFF), Color(0x00FFFFFF)],
    ).createShader(size.toRect());

  @override
  void render(Canvas canvas) => canvas.drawRect(size.toRect(), _paint);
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
        ..color = Color.fromRGBO(255, 255, 255, 0.8 * fade),
    );
  }
}

import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:match3_rules/match3_rules.dart';

import '../skins/skin.dart';
import '../ui/art.dart';
import 'board_geometry.dart';
import 'game_bloc.dart';
import 'ice_view.dart';

/// Надпись, которая следит за состоянием партии.
class HudText extends TextComponent
    with FlameBlocListenable<GameBloc, GameState> {
  HudText({
    required this.label,
    required super.position,
    required super.textRenderer,
    required super.anchor,
  });

  final String Function(GameState state) label;

  @override
  void onInitialState(GameState state) => text = label(state);

  @override
  void onNewState(GameState state) => text = label(state);
}

/// Полоса, которая плавно догоняет состояние партии.
class FillBar extends PositionComponent
    with FlameBlocReader<GameBloc, GameState> {
  FillBar(
    Skin skin,
    String name, {
    required super.position,
    required super.size,
    required this.value,
  }) : _sprite = skin.sprite(name);

  final double Function(GameState state) value;
  final Sprite _sprite;
  double _shown = 0;

  @override
  void update(double dt) {
    final target = min(1.0, value(bloc.state));
    _shown += (target - _shown) * min(1, dt * 10);
  }

  @override
  void render(Canvas canvas) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width * _shown, height),
        Radius.circular(height / 2),
      ),
    );
    _sprite.render(canvas, size: size);
  }
}

/// Цель по очкам: счёт, шкала и сколько нужно набрать.
class ScoreGoal extends PositionComponent {
  ScoreGoal(Skin skin, Level rules)
    : super(
        children: [
          HudText(
            position: Vector2(22, 84),
            anchor: Anchor.centerLeft,
            textRenderer: skin.text(skin.scoreSize, bold: true),
            label: (state) => '${state.score}',
          ),
          Picture(
            skin,
            'progress_track',
            position: Vector2(24, 124),
            size: Vector2(236, 14),
          ),
          FillBar(
            skin,
            'progress_fill',
            position: Vector2(27, 127),
            size: Vector2(230, 8),
            value: (state) => state.score / rules.score,
          ),
          Label(
            skin,
            '${rules.score}',
            Vector2(260, 151),
            anchor: Anchor.centerRight,
          ),
        ],
      );
}

/// Цель «собрать и растопить»: картинка и сколько осталось.
class GoalCounter extends PositionComponent
    with FlameBlocListenable<GameBloc, GameState> {
  GoalCounter(
    this.skin, {
    required super.position,
    required this.icon,
    required this.left,
  });

  /// По фишке на каждый цвет, за ними лёд.
  static List<GoalCounter> row(Skin skin, Level rules) {
    final goals = [
      for (final color in rules.collect.keys)
        (
          icon: SpriteComponent(
            sprite: skin.gem(color),
            size: Vector2.all(gemTile),
            anchor: Anchor.center,
            paint: smoothPaint(),
          ),
          left: (GameState state) => state.toCollect[color] ?? 0,
        ),
      if (rules.ice.isNotEmpty)
        (
          icon: IceTile(layers: 1)..anchor = Anchor.center,
          // Клетки, а не слои: число должно сходиться с тем, что видно на поле.
          left: (GameState state) => state.ice.length,
        ),
    ];
    return [
      for (final (i, (:icon, :left)) in goals.indexed)
        GoalCounter(
          skin,
          position: Vector2(48 + 76.0 * i, 88),
          icon: icon,
          left: left,
        ),
    ];
  }

  final Skin skin;
  final PositionComponent icon;
  final int Function(GameState state) left;
  late final TextComponent _count = TextComponent(
    position: Vector2(0, 40),
    anchor: Anchor.center,
    textRenderer: skin.text(18, bold: true),
  );
  bool _done = false;

  @override
  Future<void> onLoad() => addAll([icon, _count]);

  @override
  void onInitialState(GameState state) => _show(state);

  @override
  void onNewState(GameState state) => _show(state);

  void _show(GameState state) {
    final count = left(state);
    _count.text = count == 0 ? '' : '$count';
    _done = count == 0;
  }

  /// Галочка на месте числа. В шрифтах стилей её нет.
  @override
  void render(Canvas canvas) {
    if (!_done) return;
    canvas.drawPath(
      Path()
        ..moveTo(-9, 40)
        ..lineTo(-2, 47)
        ..lineTo(10, 33),
      Paint()
        ..color = skin.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
}

class SoundButton extends PositionComponent
    with TapCallbacks, FlameBlocReader<GameBloc, GameState> {
  SoundButton(Skin skin)
    : _on = skin.sprite('sound_on'),
      _off = skin.sprite('sound_off'),
      super(position: Vector2(334, 642), size: Vector2.all(48));

  final Sprite _on, _off;

  @override
  void onTapDown(TapDownEvent event) => bloc.add(const SoundToggled());

  @override
  void render(Canvas canvas) => (bloc.state.muted ? _off : _on).render(
    canvas,
    // Поля картинки заняты тенью.
    position: Vector2.all(-16),
    size: Vector2.all(80),
    overridePaint: smoothPaint(),
  );
}

/// Множитель звена, появляется под полем.
class MultiplierBadge extends Picture {
  MultiplierBadge(Skin skin, int multiplier)
    : super(
        skin,
        'chain_x$multiplier',
        position: Vector2(162, 658),
        size: Vector2(150, 90),
        anchor: Anchor.center,
      ) {
    scale = Vector2.zero();
    addAll([
      popIn(),
      ScaleEffect.to(
        Vector2.zero(),
        EffectController(duration: 0.15, startDelay: 0.75),
      ),
      RemoveEffect(delay: 0.9),
    ]);
  }
}

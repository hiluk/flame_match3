import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:match3_rules/match3_rules.dart';

import '../ui/art.dart';
import '../ui/drawing.dart';
import '../ui/texts.dart';
import '../ui/theme.dart';
import 'game_bloc.dart';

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
  FillBar({required super.position, required super.size, required this.value});

  static final _track = Paint()..color = Palette.track;
  static final _fill = Paint()..color = Palette.yellow;

  final double Function(GameState state) value;
  double _shown = 0;

  @override
  void update(double dt) {
    final target = min(1.0, value(bloc.state));
    _shown += (target - _shown) * min(1, dt * 10);
  }

  @override
  void render(Canvas canvas) => canvas
    ..drawRect(size.toRect(), _track)
    ..drawRect(Rect.fromLTWH(0, 0, width * _shown, height), _fill);
}

/// Сколько ходов осталось. Последние ходы стоят на красном листе.
class MovesCounter extends Component with FlameBlocReader<GameBloc, GameState> {
  static const _lastMoves = 3;
  static final _number = textPaint(72, weight: FontWeight.w800);
  static final _word = textPaint(15);
  static final _lastNumber = textPaint(
    60,
    weight: FontWeight.w800,
    color: Colors.white,
  );
  static final _lastWord = textPaint(
    15,
    weight: FontWeight.w600,
    color: Colors.white,
  );

  @override
  void render(Canvas canvas) {
    final moves = bloc.state.movesLeft;
    final word = movesWord(moves);
    if (moves > _lastMoves) {
      _number.render(
        canvas,
        '$moves',
        Vector2(376, 48),
        anchor: Anchor.centerRight,
      );
      _word.render(canvas, word, Vector2(376, 95), anchor: Anchor.centerRight);
      return;
    }
    canvas
      ..save()
      ..translate(286, 14);
    drawSheet(
      canvas,
      const Size(98, 108),
      color: Palette.red,
      fold: 16,
      foldColor: Palette.redFold,
    );
    _lastNumber.render(
      canvas,
      '$moves',
      Vector2(49, 42),
      anchor: Anchor.center,
    );
    _lastWord.render(canvas, word, Vector2(49, 82), anchor: Anchor.center);
    canvas.restore();
  }
}

/// Цель по очкам: счёт, шкала и сколько нужно набрать.
class ScoreGoal extends PositionComponent {
  ScoreGoal(Level rules)
    : super(
        children: [
          HudText(
            position: Vector2(24, 70),
            anchor: Anchor.centerLeft,
            textRenderer: textPaint(44, weight: FontWeight.w800),
            label: (state) => '${state.score}',
          ),
          FillBar(
            position: Vector2(24, 102),
            size: Vector2(210, 12),
            value: (state) => state.score / rules.score,
          ),
          Label(
            'из ${rules.score} очков',
            Vector2(24, 129),
            anchor: Anchor.centerLeft,
          ),
        ],
      );
}

/// Цель «собрать и раскрыть»: картинка и сколько осталось.
class GoalCounter extends PositionComponent
    with FlameBlocListenable<GameBloc, GameState> {
  GoalCounter._({
    required super.position,
    required this.icon,
    required this.left,
    this.isOnly = false,
  });

  /// По фигурке на каждый цвет, за ними лёд.
  static List<GoalCounter> row(Level rules) {
    final hasDouble = rules.ice.any((line) => line.contains('2'));
    final isOnly = rules.collect.isEmpty;
    final goals = [
      for (final color in rules.collect.keys)
        (
          icon: Piece(color, side: 52) as PositionComponent,
          left: (GameState state) => state.toCollect[color] ?? 0,
        ),
      if (rules.ice.isNotEmpty)
        (
          icon: DrawnIcon(
            (canvas, side) => drawIceIcon(canvas, side, hasDouble: hasDouble),
            side: isOnly ? 60 : 52,
            position: Vector2.zero(),
          ),
          // Клетки, а не слои: число должно сходиться с тем, что видно на поле.
          left: (GameState state) => state.ice.length,
        ),
    ];
    return [
      for (final (i, (:icon, :left)) in goals.indexed)
        GoalCounter._(
          position: Vector2(50 + 68.0 * i, isOnly ? 80 : 74),
          icon: icon,
          left: left,
          isOnly: isOnly,
        ),
    ];
  }

  final PositionComponent icon;
  final int Function(GameState state) left;

  /// Единственная цель крупнее: число справа от картинки, под ним двойной лёд.
  final bool isOnly;

  late final TextComponent _count = TextComponent(
    position: isOnly ? Vector2(46, -12) : Vector2(0, 45),
    anchor: isOnly ? Anchor.centerLeft : Anchor.center,
    textRenderer: textPaint(isOnly ? 42 : 24, weight: FontWeight.w800),
  );
  static final _double = textPaint(15);
  bool _isDone = false;
  int _doubles = 0;

  @override
  Future<void> onLoad() => addAll([icon, _count]);

  @override
  void onInitialState(GameState state) => _show(state);

  @override
  void onNewState(GameState state) => _show(state);

  void _show(GameState state) {
    final count = left(state);
    _count.text = count == 0 ? '' : '$count';
    _isDone = count == 0;
    _doubles = state.ice.values.where((layers) => layers > 1).length;
  }

  /// Галочка на месте числа: в шрифте её нет.
  @override
  void render(Canvas canvas) {
    if (_isDone) {
      canvas
        ..save()
        ..translate(isOnly ? 48 : -13, isOnly ? -20 : 32);
      drawCheckIcon(canvas, isOnly ? 40 : 26);
      canvas.restore();
    } else if (isOnly && _doubles > 0) {
      _double.render(
        canvas,
        'двойных $_doubles',
        Vector2(46, 21),
        anchor: Anchor.centerLeft,
      );
    }
  }
}

/// Множитель звена, появляется под полем.
class MultiplierBadge extends PositionComponent {
  MultiplierBadge(int multiplier)
    : super(
        position: Vector2(346, 594),
        size: Vector2(52, 32),
        anchor: Anchor.center,
        priority: 5,
        children: [
          Label(
            '×$multiplier',
            Vector2(26, 16),
            size: 20,
            weight: FontWeight.w800,
          ),
          ScaleEffect.to(
            Vector2.zero(),
            EffectController(duration: 0.15, startDelay: 0.75),
          ),
          RemoveEffect(delay: 0.9),
        ],
      ) {
    popIn(this);
  }

  @override
  void render(Canvas canvas) =>
      drawSheet(canvas, size.toSize(), color: Palette.yellow);
}

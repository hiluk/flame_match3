import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' hide Image;

import 'match3.dart';

const _cell = 52.0;
const _board = _cell * boardSize;

/// Заглушка вместо графики: цвет и число углов.
const _looks = {
  GemColor.red: (color: Color(0xFFE05263), sides: 3, turn: 0.0),
  GemColor.yellow: (color: Color(0xFFE8C547), sides: 4, turn: 0.0),
  GemColor.green: (color: Color(0xFF58A978), sides: 24, turn: 0.0),
  GemColor.blue: (color: Color(0xFF4C8FD6), sides: 4, turn: pi / 4),
  GemColor.purple: (color: Color(0xFF9B5DE5), sides: 6, turn: 0.0),
};

TextPaint _text(double size, [Color color = Colors.white]) => TextPaint(
  style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w600),
);

Vector2 _center(num row, num col) =>
    Vector2((col + 0.5) * _cell, (row + 0.5) * _cell);

class Match3Game extends FlameGame {
  Match3Game({Random? rng})
    : _rng = rng ?? Random(),
      super(
        camera: CameraComponent.withFixedResolution(width: 400, height: 700),
      );

  final Random _rng;
  late Match3 model = Match3(_rng);
  late final board = BoardView(onSwipe: _onSwipe);
  final _score = TextComponent(
    position: Vector2(200, 60),
    anchor: Anchor.center,
    textRenderer: _text(26),
  );
  final _moves = TextComponent(
    position: Vector2(200, 95),
    anchor: Anchor.center,
    textRenderer: _text(18, const Color(0xFFAAB3C5)),
  );
  final _message = TextComponent(
    position: Vector2(200, 570),
    anchor: Anchor.center,
    textRenderer: _text(22, const Color(0xFFE8C547)),
  );

  /// Пока каскад проигрывается, ввод закрыт.
  bool isAnimating = false;

  @override
  Color backgroundColor() => const Color(0xFF1B1F2A);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    await world.addAll([board, _score, _moves, _message]);
    _start();
  }

  void _start() {
    model = Match3(_rng);
    board.reset(model.grid);
    _score.text = 'Очки: 0 / $goalScore';
    _moves.text = 'Ходов: ${model.movesLeft}';
    _message.text = 'Меняйте соседние фишки свайпом';
  }

  Future<void> _onSwipe(Cell from, Cell to) async {
    if (isAnimating || model.status != GameStatus.playing) return;
    isAnimating = true;
    final first = model.grid[from.row][from.col];
    final second = model.grid[to.row][to.col];
    final steps = model.swap(from, to);
    _message.text = '';
    await board.animateSwap(first, second, returns: steps.isEmpty);
    _moves.text = 'Ходов: ${model.movesLeft}';
    for (final step in steps) {
      _score.text = 'Очки: ${step.score} / $goalScore';
      _message.text = switch (step.chain) {
        0 => 'Ходов нет, перемешиваем',
        1 => '',
        final chain => 'Каскад ×$chain',
      };
      await board.animateStep(step);
    }
    isAnimating = false;
    if (model.status != GameStatus.playing) {
      world.add(
        EndPanel(won: model.status == GameStatus.won, onRestart: _start),
      );
    }
  }
}

class BoardView extends PositionComponent with DragCallbacks {
  BoardView({required this.onSwipe})
    : super(position: Vector2(18, 140), size: Vector2.all(_board));

  final void Function(Cell from, Cell to) onSwipe;
  final _gems = <Gem, GemView>{};

  /// Обрезает фишки, которые ещё падают из-за верхнего края.
  final _clip = ClipComponent.rectangle(size: Vector2.all(_board));

  Vector2? _dragStart;
  final _dragDelta = Vector2.zero();

  @override
  Future<void> onLoad() async => add(_clip);

  void reset(List<List<Gem>> grid) {
    _clip.removeAll(_gems.values);
    _gems.clear();
    for (final (row, line) in grid.indexed) {
      for (final (col, gem) in line.indexed) {
        _spawn(gem, _center(row, col));
      }
    }
  }

  GemView _spawn(Gem gem, Vector2 position) {
    final view = _gems[gem] = GemView(gem, position);
    _clip.add(view);
    return view;
  }

  Future<void> animateSwap(Gem a, Gem b, {required bool returns}) {
    final viewA = _gems[a]!, viewB = _gems[b]!;
    final toA = viewB.position.clone(), toB = viewA.position.clone();
    EffectController controller() => EffectController(
      duration: 0.15,
      reverseDuration: returns ? 0.15 : null,
      curve: Curves.easeInOut,
    );
    return _run([
      (viewA, MoveEffect.to(toA, controller())),
      (viewB, MoveEffect.to(toB, controller())),
    ]);
  }

  Future<void> animateStep(CascadeStep step) async {
    final removed = [for (final gem in step.removed) _gems.remove(gem)!];
    for (final MapEntry(key: gem, value: cell) in step.created.entries) {
      _spawn(gem, _center(cell.row, cell.col));
    }
    await _run([
      for (final view in removed)
        (
          view,
          ScaleEffect.to(Vector2.zero(), EffectController(duration: 0.18)),
        ),
    ]);
    _clip.removeAll(removed);

    final moves = <(GemView, Effect)>[];
    for (var col = 0; col < boardSize; col++) {
      final column = [for (final row in step.grid) row[col]];
      final fresh = column.where((gem) => !_gems.containsKey(gem)).length;
      for (final (row, gem) in column.indexed) {
        final view = _gems[gem] ?? _spawn(gem, _center(row - fresh, col));
        final target = _center(row, col);
        final cells = view.position.distanceTo(target) / _cell;
        if (cells < 0.01) continue;
        moves.add((
          view,
          MoveEffect.to(
            target,
            EffectController(
              duration: 0.12 + 0.05 * cells,
              curve: Curves.easeIn,
            ),
          ),
        ));
      }
    }
    await _run(moves);
  }

  Future<void> _run(List<(GemView, Effect)> animations) => Future.wait([
    for (final (view, effect) in animations)
      () {
        view.add(effect);
        return effect.completed;
      }(),
  ]);

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _dragStart = event.localPosition.clone();
    _dragDelta.setZero();
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    final start = _dragStart;
    if (start == null) return;
    _dragDelta.add(event.localDelta);
    final (dx, dy) = (_dragDelta.x, _dragDelta.y);
    if (max(dx.abs(), dy.abs()) < _cell * 0.4) return;
    _dragStart = null;
    final from = (row: start.y ~/ _cell, col: start.x ~/ _cell);
    final to = dx.abs() > dy.abs()
        ? (row: from.row, col: from.col + dx.sign.toInt())
        : (row: from.row + dy.sign.toInt(), col: from.col);
    if (_contains(from) && _contains(to)) onSwipe(from, to);
  }

  bool _contains(Cell cell) =>
      cell.row >= 0 &&
      cell.row < boardSize &&
      cell.col >= 0 &&
      cell.col < boardSize;

  @override
  void render(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), const Radius.circular(8)),
      Paint()..color = const Color(0xFF2A3040),
    );
  }
}

class GemView extends PositionComponent {
  GemView(this.gem, Vector2 position)
    : super(
        position: position,
        size: Vector2.all(_cell),
        anchor: Anchor.center,
      );

  final Gem gem;
  late final _paint = Paint()..color = _looks[gem.color]!.color;
  late final _shape = _polygon();
  static final _stripe = Paint()
    ..color = Colors.white
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;

  Path _polygon() {
    final look = _looks[gem.color]!;
    return Path()..addPolygon([
      for (var i = 0; i < look.sides; i++)
        Offset(_cell / 2, _cell / 2) +
            Offset.fromDirection(
              2 * pi * i / look.sides - pi / 2 + look.turn,
              _cell * 0.42,
            ),
    ], true);
  }

  @override
  void render(Canvas canvas) {
    canvas.drawPath(_shape, _paint);
    const middle = _cell / 2, start = _cell * 0.3, end = _cell * 0.7;
    switch (gem.bonus) {
      case Bonus.row:
        canvas.drawLine(
          const Offset(start, middle),
          const Offset(end, middle),
          _stripe,
        );
      case Bonus.column:
        canvas.drawLine(
          const Offset(middle, start),
          const Offset(middle, end),
          _stripe,
        );
      case null:
    }
  }
}

class EndPanel extends PositionComponent with TapCallbacks {
  EndPanel({required this.won, required this.onRestart})
    : super(size: Vector2(400, 700), priority: 10);

  final bool won;
  final VoidCallback onRestart;

  @override
  void onTapDown(TapDownEvent event) {
    removeFromParent();
    onRestart();
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(size.toRect(), Paint()..color = const Color(0xD91B1F2A));
    _text(36).render(
      canvas,
      won ? 'Победа!' : 'Ходы закончились',
      Vector2(200, 310),
      anchor: Anchor.center,
    );
    _text(20, const Color(0xFFE8C547)).render(
      canvas,
      'Нажмите, чтобы сыграть ещё',
      Vector2(200, 360),
      anchor: Anchor.center,
    );
  }
}

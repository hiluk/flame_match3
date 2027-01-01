import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/art.dart';
import '../ui/drawing.dart';
import 'board_geometry.dart';

/// Первый ход: какую фигурку куда вести и какие клетки это покажут.
typedef TutorialMove = ({GemColor color, Cell from, Cell to, Set<Cell> cells});

/// Выбирает обмен, который соберёт три фигурки цвета [goal], а если такого
/// нет — любой.
TutorialMove? findTutorialMove(List<List<Gem>> grid, GemColor goal) {
  final moves = [for (final move in validMoves(grid)) ..._describe(grid, move)];
  return moves.where((move) => move.color == goal).firstOrNull ??
      moves.firstOrNull;
}

/// Один обмен может собрать два ряда, по одному с каждой стороны.
List<TutorialMove> _describe(List<List<Gem>> grid, Move move) {
  final (a, b) = move;
  final swapped = [
    for (final row in grid) [...row],
  ];
  swapped[a.row][a.col] = grid[b.row][b.col];
  swapped[b.row][b.col] = grid[a.row][a.col];
  return [
    for (final run in findRuns(swapped))
      if (run.contains(b) ? (a, b) : (b, a) case (final from, final to))
        (
          color: grid[from.row][from.col].color,
          from: from,
          to: to,
          cells: {...run, from},
        ),
  ];
}

/// Подсказка первой партии: лишние клетки приглушены, стрелка показывает ход.
class Tutorial extends PositionComponent {
  Tutorial(this.move, {required this.goal, required Vector2 boardPosition})
    : _board = boardPosition,
      super(priority: 1);

  final TutorialMove move;

  /// Цвет, который нужен для победы.
  final GemColor goal;
  final Vector2 _board;

  static final _dim = Paint()..color = const Color(0xCCCAD6F6);

  @override
  Future<void> onLoad() {
    final (:color, :from, :to, cells: _) = move;
    final step = Vector2(
      (to.col - from.col).toDouble(),
      (to.row - from.row).toDouble(),
    );
    // Стрелка стоит сбоку от фигурок, у края поля — с другой стороны.
    final side = step.x == 0
        ? Vector2(from.col == boardSize - 1 ? -1 : 1, 0)
        : Vector2(0, from.row == boardSize - 1 ? -1 : 1);
    final middle =
        _board +
        (cellCenter(from.row, from.col) + cellCenter(to.row, to.col)) / 2;
    return addAll([
      DrawnIcon(
          drawArrowIcon,
          side: 44,
          position: middle + side * 25 - step * 4,
        )
        ..angle = step.screenAngle() - _right
        ..add(
          MoveEffect.by(
            step * 8,
            EffectController(
              duration: 0.5,
              alternate: true,
              infinite: true,
              curve: Curves.easeInOut,
            ),
          ),
        ),
      Label(
        'Проведите ${_name(color)} ${_direction(step)}',
        Vector2(200, 551),
        size: 24,
        weight: FontWeight.w800,
      ),
      Label(
        color == goal
            ? 'Три в ряд исчезнут и пойдут в цель'
            : 'Три в ряд исчезнут, сверху упадут новые',
        Vector2(200, 582),
        size: 16,
      ),
    ]);
  }

  static final _right = Vector2(1, 0).screenAngle();

  static String _name(GemColor color) => switch (color) {
    GemColor.red => 'лису',
    GemColor.yellow => 'рыбу',
    GemColor.green => 'ёлку',
    GemColor.blue => 'кораблик',
    GemColor.purple => 'бабочку',
  };

  static String _direction(Vector2 step) => switch ((step.x, step.y)) {
    (1, _) => 'вправо',
    (-1, _) => 'влево',
    (_, 1) => 'вниз',
    _ => 'вверх',
  };

  @override
  void render(Canvas canvas) {
    for (var row = 0; row < boardSize; row++) {
      for (var col = 0; col < boardSize; col++) {
        if (move.cells.contains((row: row, col: col))) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            _board.x + col * cellSize,
            _board.y + row * cellSize,
            cellSize,
            cellSize,
          ),
          _dim,
        );
      }
    }
  }
}

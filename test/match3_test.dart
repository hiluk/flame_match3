import 'dart:math';

import 'package:flame_match3/match3.dart';
import 'package:flutter_test/flutter_test.dart';

/// Поле, где нет ни рядов, ни ходов: цвет клетки равен (col + 2·row) mod 5.
List<List<Gem>> stuckGrid() => [
  for (var row = 0; row < boardSize; row++)
    [
      for (var col = 0; col < boardSize; col++)
        Gem(GemColor.values[(col + 2 * row) % 5]),
    ],
];

void main() {
  test('новое поле без готовых рядов и с доступным ходом', () {
    for (var seed = 0; seed < 200; seed++) {
      final grid = Match3(Random(seed)).grid;
      expect(findRuns(grid), isEmpty);
      expect(validMoves(grid), isNotEmpty);
    }
  });

  test('обмен без совпадения не тратит ход и не меняет поле', () {
    final before = stuckGrid();
    final game = Match3.from(before, Random(1));
    expect(game.swap((row: 0, col: 0), (row: 0, col: 1)), isEmpty);
    expect(game.movesLeft, movesPerGame);
    expect(game.grid, before);
  });

  test('три в ряд дают очки и тратят один ход', () {
    // Не хватает одной красной: она стоит под рядом.
    final grid = stuckGrid();
    grid[6][0] = Gem(GemColor.red);
    grid[6][1] = Gem(GemColor.red);
    grid[5][2] = Gem(GemColor.red);
    grid[6][2] = Gem(GemColor.blue);
    grid[6][3] = Gem(GemColor.yellow);
    final game = Match3.from(grid, Random(1));
    final steps = game.swap((row: 5, col: 2), (row: 6, col: 2));
    expect(steps.first.removed, hasLength(3));
    expect(steps.first.score, 3 * pointsPerGem);
    expect(game.movesLeft, movesPerGame - 1);
  });

  test('четыре в ряд оставляют бонус на месте обмена', () {
    final grid = stuckGrid();
    for (final col in [0, 1, 3]) {
      grid[6][col] = Gem(GemColor.red);
    }
    grid[5][2] = Gem(GemColor.red);
    grid[6][2] = Gem(GemColor.blue);
    grid[6][4] = Gem(GemColor.yellow);
    final step = Match3.from(
      grid,
      Random(1),
    ).swap((row: 5, col: 2), (row: 6, col: 2)).first;
    final MapEntry(key: gem, value: cell) = step.created.entries.single;
    expect((gem.color, gem.bonus), (GemColor.red, Bonus.row));
    expect(cell, (row: 6, col: 2));
    expect(step.grid[6][2], same(gem));
  });

  test('бонус очищает линию и запускает задетый бонус', () {
    final grid = stuckGrid();
    grid[6][0] = Gem(GemColor.red, Bonus.row);
    grid[6][1] = Gem(GemColor.red);
    grid[5][2] = Gem(GemColor.red);
    grid[6][2] = Gem(GemColor.blue);
    grid[6][3] = Gem(GemColor.yellow);
    grid[6][5] = Gem(grid[6][5].color, Bonus.column);
    final step = Match3.from(
      grid,
      Random(1),
    ).swap((row: 5, col: 2), (row: 6, col: 2)).first;
    expect(step.removed, hasLength(2 * boardSize - 1));
  });

  test('поле без ходов перемешивается теми же фишками', () {
    final grid = stuckGrid();
    expect(validMoves(grid), isEmpty);
    final game = Match3.from(grid, Random(1));
    expect(game.shuffleIfStuck(), isNotNull);
    expect(findRuns(game.grid), isEmpty);
    expect(validMoves(game.grid), isNotEmpty);
    expect(
      {for (final row in game.grid) ...row},
      {for (final row in grid) ...row},
    );
  });

  test('после каждого хода поле устойчиво, а партия заканчивается', () {
    for (var seed = 0; seed < 200; seed++) {
      final rng = Random(seed);
      final game = Match3(rng);
      while (game.status == GameStatus.playing) {
        final moves = validMoves(game.grid);
        final (a, b) = moves[rng.nextInt(moves.length)];
        expect(game.swap(a, b), isNotEmpty);
        expect(findRuns(game.grid), isEmpty);
        expect(validMoves(game.grid), isNotEmpty);
        expect({for (final row in game.grid) ...row}, hasLength(49));
      }
      expect(game.movesLeft == 0 || game.score >= goalScore, isTrue);
    }
  });
}

import 'dart:math';

import 'package:match3_rules/match3_rules.dart';
import 'package:test/test.dart';

/// Поле, где нет ни рядов, ни ходов: цвет клетки равен (col + 2·row) mod 5.
List<List<Gem>> stuckGrid() => [
  for (var row = 0; row < boardSize; row++)
    [
      for (var col = 0; col < boardSize; col++)
        Gem(GemColor.values[(col + 2 * row) % 5]),
    ],
];

void main() {
  test('изменение правил требует новой версии', () {
    var hash = 0;
    for (var seed = 0; seed < 50; seed++) {
      final game = Match3(Random(seed));
      while (game.status == GameStatus.playing) {
        final (a, b) = validMoves(game.grid).last;
        game.swap(a, b);
      }
      hash = (hash * 31 + game.score + game.movesLeft) % 1000003;
    }
    expect(
      (rulesVersion, hash),
      (2, 902048),
      reason: 'Увеличьте rulesVersion и запишите новую пару',
    );
  });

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
    expect(
      step.shots.map((shot) => (shot.cell, shot.bonus)),
      unorderedEquals([
        ((row: 6, col: 0), Bonus.row),
        ((row: 6, col: 5), Bonus.column),
      ]),
    );
  });

  /// Первое звено обмена двух заданных фишек в середине поля без ходов.
  CascadeStep swapPair(Gem a, Gem b) {
    final grid = stuckGrid();
    grid[3][3] = a;
    grid[3][4] = b;
    return Match3.from(
      grid,
      Random(1),
    ).swap((row: 3, col: 3), (row: 3, col: 4)).first;
  }

  int count(GemColor color) => [
    for (final row in stuckGrid()) ...row,
  ].where((gem) => gem.color == color).length;

  // В клетках (3, 3) и (3, 4) по раскладке стоят purple и red.
  test('два линейных бонуса очищают крест', () {
    for (final (a, b) in [
      (Bonus.row, Bonus.row),
      (Bonus.column, Bonus.column),
      (Bonus.row, Bonus.column),
    ]) {
      final step = swapPair(Gem(GemColor.purple, a), Gem(GemColor.red, b));
      expect(step.removed, hasLength(2 * boardSize - 1));
      const cell = (row: 3, col: 4);
      expect(step.shots.map((shot) => (shot.cell, shot.bonus)), [
        (cell, Bonus.row),
        (cell, Bonus.column),
      ]);
    }
  });

  /// Исчезли ровно клетки 3×3 вокруг [center] и все фишки цвета [color].
  void expectBombed(
    CascadeStep step,
    List<List<Gem>> grid,
    Cell center,
    GemColor color,
  ) {
    expect(step.removed.toSet(), {
      for (final (row, line) in grid.indexed)
        for (final (col, gem) in line.indexed)
          if (gem.color == color ||
              (row - center.row).abs() <= 1 && (col - center.col).abs() <= 1)
            gem,
    });
  }

  test('цветная бомба убирает цвет соседа и клетки вокруг себя', () {
    for (final (from, to) in [
      ((row: 3, col: 3), (row: 3, col: 4)),
      // В углу взрыв обрезан краями поля.
      ((row: 0, col: 1), (row: 0, col: 0)),
    ]) {
      final grid = stuckGrid();
      final color = grid[to.row][to.col].color;
      final bomb = Gem(grid[from.row][from.col].color, Bonus.color);
      grid[from.row][from.col] = bomb;
      final step = Match3.from(grid, Random(1)).swap(from, to).first;
      grid[from.row][from.col] = grid[to.row][to.col];
      grid[to.row][to.col] = bomb;
      expectBombed(step, grid, to, color);
    }
  });

  test('задетая рядом бомба убирает свой цвет и клетки вокруг себя', () {
    final grid = stuckGrid();
    grid[6][0] = Gem(GemColor.red, Bonus.color);
    grid[6][1] = Gem(GemColor.red);
    grid[5][2] = Gem(GemColor.red);
    grid[6][2] = Gem(GemColor.blue);
    grid[6][3] = Gem(GemColor.yellow);
    final step = Match3.from(
      grid,
      Random(1),
    ).swap((row: 5, col: 2), (row: 6, col: 2)).first;
    expectBombed(step, grid, (row: 6, col: 0), GemColor.red);
  });

  test('цветная бомба с линией повторяет линию в каждой фишке цвета', () {
    final step = swapPair(
      Gem(GemColor.purple, Bonus.color),
      Gem(GemColor.red, Bonus.row),
    );
    // Красные есть в каждой строке, поэтому исчезает всё поле.
    expect(step.removed, hasLength(boardSize * boardSize));
    // Ракета вылетает из каждой красной фишки, бомба взрывается один раз.
    final fired = step.shots.map((shot) => shot.bonus).toList();
    expect(fired.where((bonus) => bonus == Bonus.color), hasLength(1));
    expect(
      fired.where((bonus) => bonus == Bonus.row),
      hasLength(count(GemColor.red)),
    );
  });

  test('две цветные бомбы очищают поле', () {
    final step = swapPair(
      Gem(GemColor.purple, Bonus.color),
      Gem(GemColor.red, Bonus.color),
    );
    expect(step.removed, hasLength(boardSize * boardSize));
  });

  test('пять в ряд дают цветную бомбу', () {
    final grid = stuckGrid();
    for (final col in [0, 1, 3, 4]) {
      grid[6][col] = Gem(GemColor.red);
    }
    grid[5][2] = Gem(GemColor.red);
    grid[6][2] = Gem(GemColor.blue);
    grid[6][5] = Gem(GemColor.yellow);
    final step = Match3.from(
      grid,
      Random(1),
    ).swap((row: 5, col: 2), (row: 6, col: 2)).first;
    expect(step.created.keys.single.bonus, Bonus.color);
  });

  test('полная шкала запускает каждый из эффектов и тратит заряд', () {
    final seen = <ChargeEffect>{};
    for (var seed = 0; seed < 50; seed++) {
      final game = Match3(Random(seed))..charge = chargeGoal - 1;
      final (a, b) = validMoves(game.grid).first;
      final steps = game.swap(a, b);
      final index = steps.indexWhere((step) => step.effect != null);
      final step = steps[index], before = steps[index - 1];
      seen.add(step.effect!);
      final gained = step.effect == ChargeEffect.bonuses
          ? 0
          : step.removed.length;
      expect(step.charge, before.charge - chargeGoal + gained);
      expect(step.blast != null, step.effect == ChargeEffect.blast);
      if (step.effect == ChargeEffect.bonuses) {
        expect(step.created, hasLength(3));
        expect(step.score, before.score);
      } else {
        expect(step.score, greaterThan(before.score));
      }
      expect(steps.where((step) => step.effect != null), hasLength(1));
    }
    expect(seen, ChargeEffect.values.toSet());
  });

  test('множитель каскада растёт только до потолка', () {
    final multipliers = <int, int>{};
    for (var seed = 0; seed < 300; seed++) {
      final game = Match3(Random(seed));
      final (a, b) = validMoves(game.grid).first;
      var score = 0;
      for (final step in game.swap(a, b)) {
        if (step.chain == 0) continue;
        final points = (step.score - score) ~/ pointsPerGem;
        expect(points, step.removed.length * step.multiplier);
        multipliers[step.chain] = step.multiplier;
        score = step.score;
      }
    }
    expect(multipliers[2], 2);
    expect(multipliers[maxMultiplier + 1], maxMultiplier);
  });

  test('первый ход не выигрывает партию', () {
    for (var seed = 0; seed < 5000; seed++) {
      final rng = Random(seed);
      final game = Match3(rng);
      final moves = validMoves(game.grid);
      final (a, b) = moves[rng.nextInt(moves.length)];
      game.swap(a, b);
      expect(game.status, GameStatus.playing, reason: 'seed $seed');
    }
  });

  test('найдены ровно те ходы, что дают ряд', () {
    for (var seed = 0; seed < 50; seed++) {
      final grid = Match3(Random(seed)).grid;
      final expected = <Move>[];
      for (var row = 0; row < boardSize; row++) {
        for (var col = 0; col < boardSize; col++) {
          for (final (r, c) in [(row, col + 1), (row + 1, col)]) {
            if (r == boardSize || c == boardSize) continue;
            final copy = [
              for (final line in grid) [...line],
            ];
            copy[row][col] = grid[r][c];
            copy[r][c] = grid[row][col];
            if (findRuns(copy).isNotEmpty) {
              expected.add(((row: row, col: col), (row: r, col: c)));
            }
          }
        }
      }
      expect(validMoves(grid), expected);
    }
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

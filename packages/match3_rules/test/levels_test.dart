import 'dart:math';

import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:test/test.dart';

const _noIce = '.......';

/// Поле без рядов, где обмен (5, 2) и (6, 2) собирает три красных
/// в нижней строке.
Match3 _oneMoveAway(Level level) {
  final grid = [
    for (var row = 0; row < boardSize; row++)
      [
        for (var col = 0; col < boardSize; col++)
          Gem(GemColor.values[(col + 2 * row) % 5]),
      ],
  ];
  grid[6][0] = Gem(GemColor.red);
  grid[6][1] = Gem(GemColor.red);
  grid[5][2] = Gem(GemColor.red);
  grid[6][2] = Gem(GemColor.blue);
  grid[6][3] = Gem(GemColor.yellow);
  return Match3.from(grid, Random(1), level);
}

List<CascadeStep> _match(Match3 game) =>
    game.swap((row: 5, col: 2), (row: 6, col: 2));

List<String> _bottomIce(String row) => [
  for (var i = 1; i < boardSize; i++) _noIce,
  row,
];

void main() {
  test('собранный цвет выигрывает уровень', () {
    final game = _oneMoveAway(
      const Level(moves: 5, collect: {GemColor.red: 3}),
    );
    expect(game.status, GameStatus.playing);
    expect(_match(game).first.toCollect, isEmpty);
    expect(game.status, GameStatus.won);
    expect(game.movesLeft, 4);
  });

  test('фишки другого цвета цель не приближают', () {
    final game = _oneMoveAway(
      const Level(moves: 5, collect: {GemColor.red: 5, GemColor.green: 40}),
    );
    expect(_match(game).first.toCollect, {GemColor.red: 2, GemColor.green: 40});
  });

  test('убранная фишка снимает под собой один слой льда', () {
    final game = _oneMoveAway(Level(moves: 5, ice: _bottomIce('121...1')));
    expect(_match(game).first.ice, {(row: 6, col: 1): 1, (row: 6, col: 6): 1});
  });

  test('для победы нужны все цели', () {
    final game = _oneMoveAway(
      const Level(moves: 1, score: goalScore, collect: {GemColor.red: 3}),
    );
    _match(game);
    expect(game.toCollect, isEmpty);
    expect(game.status, GameStatus.lost);
  });

  test('звёзды зависят от сбережённых ходов', () {
    const level = Level(moves: 10, twoStars: 3, threeStars: 6);
    expect([0, 2, 3, 5, 6, 9].map(level.stars), [1, 1, 2, 2, 3, 3]);
  });

  test('уровни описаны верно', () {
    for (final (index, level) in levels.indexed) {
      final reason = 'уровень ${index + 1}';
      expect(Match3(Random(1), level).status, GameStatus.playing);
      expect(level.ice.length, anyOf(0, boardSize), reason: reason);
      for (final row in level.ice) {
        expect(row, matches('^[.12]{$boardSize}\$'), reason: reason);
      }
      expect(level.twoStars, greaterThan(0), reason: reason);
      expect(level.threeStars, greaterThan(level.twoStars), reason: reason);
      expect(level.threeStars, lessThan(level.moves), reason: reason);
    }
  });
}

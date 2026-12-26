// Сложность уровней и партии на рекорд: сколько партий выигрывают боты
// и как часто получают три звезды.
// ignore_for_file: avoid_print
import 'dart:isolate';
import 'dart:math';

import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';

const _games = 1000;

typedef _Bot = Move Function(Match3 game, Random rng);

const _bots = <String, _Bot>{'обычный': _casual, 'внимательный': _attentive};

Future<void> main() async {
  final rows = await Future.wait([
    for (final (index, level) in levels.indexed)
      Isolate.run(() => _report('Уровень ${index + 1}', level)),
    Isolate.run(() => _report('На рекорд', Level.record)),
  ]);
  rows.forEach(print);
}

String _report(String name, Level level) {
  final results = [
    for (final MapEntry(key: bot, value: choose) in _bots.entries)
      '$bot ${_play(level, choose)}',
  ];
  return '$name: ${results.join('; ')}';
}

String _play(Level level, _Bot choose) {
  var wins = 0, perfect = 0;
  for (var seed = 0; seed < _games; seed++) {
    final game = Match3(Random(seed), level);
    // Свой генератор: выбор бота не должен менять падающие фишки.
    final rng = Random(seed + _games);
    while (game.status == GameStatus.playing) {
      final (from, to) = choose(game, rng);
      game.swap(from, to);
    }
    if (game.status == GameStatus.lost) continue;
    wins++;
    if (level.stars(game.movesLeft) == 3) perfect++;
  }
  String share(int count) => '${(100 * count / _games).toStringAsFixed(1)} %';
  final stars = level.threeStars > 0 ? ', три звезды ${share(perfect)}' : '';
  return 'побед ${share(wins)}$stars';
}

/// Половину ходов делает наугад.
Move _casual(Match3 game, Random rng) {
  if (rng.nextBool()) return _attentive(game, rng);
  final moves = validMoves(game.grid);
  return moves[rng.nextInt(moves.length)];
}

/// Каждый ход ведёт к цели, при равенстве ценит бонусы и число фишек.
/// Каскадов вперёд не видит.
Move _attentive(Match3 game, Random _) {
  final grid = game.grid;
  final cells = {
    for (final (row, line) in grid.indexed)
      for (final (col, gem) in line.indexed) gem: (row: row, col: col),
  };
  final ice = game.ice, toCollect = game.toCollect;
  int value(Move move) {
    final (from, to) = move;
    final CascadeStep(:removed, :created) = Match3.from(
      grid,
      Random(0),
    ).swap(from, to).first;
    var progress = 0;
    final left = {...toCollect};
    for (final gem in removed) {
      final cell = switch (cells[gem]!) {
        final cell when cell == from => to,
        final cell when cell == to => from,
        final cell => cell,
      };
      if (ice.containsKey(cell)) progress++;
      final wanted = left[gem.color] ?? 0;
      if (wanted > 0) {
        progress++;
        left[gem.color] = wanted - 1;
      }
    }
    return 10 * progress + 15 * created.length + removed.length;
  }

  final moves = validMoves(grid);
  final values = [for (final move in moves) value(move)];
  return moves[values.indexOf(values.reduce(max))];
}

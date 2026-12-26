// Подбор goalScore: сколько очков набирают боты за movesPerGame ходов.
// ignore_for_file: avoid_print
import 'dart:math';

import 'package:match3_rules/match3_rules.dart';

void main() {
  const games = 1000;
  final bots = <String, Move Function(Match3, Random)>{
    'случайный': (game, rng) {
      final moves = validMoves(game.grid);
      return moves[rng.nextInt(moves.length)];
    },
    'жадный': (game, rng) {
      int gain(Move move) => Match3.from(
        game.grid,
        Random(0),
      ).swap(move.$1, move.$2).first.removed.length;
      return validMoves(game.grid).reduce((a, b) => gain(b) > gain(a) ? b : a);
    },
  };
  for (final MapEntry(key: name, value: choose) in bots.entries) {
    final scores = <int>[];
    var bestMove = 0;
    for (var seed = 0; seed < games; seed++) {
      final rng = Random(seed);
      var total = 0;
      var game = Match3(rng);
      for (var move = 0; move < movesPerGame; move++) {
        // Счёт копим отдельно, чтобы победа не обрывала партию.
        game = Match3.from(game.grid, rng)..charge = game.charge;
        final (a, b) = choose(game, rng);
        game.swap(a, b);
        total += game.score;
        bestMove = max(bestMove, game.score);
      }
      scores.add(total);
    }
    scores.sort();
    final wins = scores.where((score) => score >= goalScore).length;
    print(
      '$name: p25 ${scores[games ~/ 4]}, медиана ${scores[games ~/ 2]}, '
      'p75 ${scores[games * 3 ~/ 4]}, побед ${100 * wins / games}%, '
      'лучший ход $bestMove',
    );
  }
}

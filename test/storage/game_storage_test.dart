import 'dart:convert';
import 'dart:math';

import 'package:flame_match3/storage/game_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Result play(int seed) {
  final game = Match3(Random(seed));
  final moves = <Move>[];
  while (game.status == GameStatus.playing) {
    final move = validMoves(game.grid).first;
    game.swap(move.$1, move.$2);
    moves.add(move);
  }
  return (replay: (seed: seed, moves: moves), score: game.score);
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('рекорд переживает перезапуск, а партия слабее его не меняет', () async {
    final results = [for (var seed = 0; seed < 5; seed++) play(seed)]
      ..sort(compareResults);
    final storage = await GameStorage.open();
    expect(storage.offerBest(results.first), isTrue);
    expect(storage.offerBest(results.last), isFalse);
    await pumpEventQueue();
    final best = (await GameStorage.open()).best!;
    expect(best.score, results.first.score);
    expect(best.replay.moves, results.first.replay.moves);

    storage.forgetBest();
    await pumpEventQueue();
    expect((await GameStorage.open()).best, isNull);
  });

  test('испорченная запись рекорда не мешает запуску', () async {
    for (final text in [
      '{',
      '{}',
      jsonEncode({'seed': 1, 'moves': <Object>[]}),
    ]) {
      await SharedPreferencesAsync().setString('match3.best', text);
      expect((await GameStorage.open()).best, isNull, reason: text);
    }
  });

  test('звёзды переживают перезапуск и не убывают', () async {
    final storage = await GameStorage.open();
    expect(storage.stars, isEmpty);
    storage
      ..saveStars(0, 2)
      ..saveStars(1, 0)
      ..saveStars(0, 1)
      ..saveStars(1, 3);
    await pumpEventQueue();
    expect((await GameStorage.open()).stars, [2, 3]);
  });

  test('испорченные звёзды не открывают уровни', () async {
    await SharedPreferencesAsync().setStringList('match3.stars', [
      '2',
      '9',
      'x',
      '3',
    ]);
    expect((await GameStorage.open()).stars, [2, 3]);
  });
}

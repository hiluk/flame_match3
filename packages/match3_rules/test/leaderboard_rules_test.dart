import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:test/test.dart';

void main() {
  test('имя очищается, а длина считается по кодам Unicode', () {
    expect(playerName(' Аня\u200b\n'), 'Аня');
    expect(playerName(' \u200b '), isNull);
    expect(playerName('я' * 16), 'я' * 16);
    expect(playerName('я' * 17), isNull);
    expect(playerName('🇦🇲' * 8), '🇦🇲' * 8);
    expect(playerName('🇦🇲' * 9), isNull);
  });

  test('партия читается из своей записи, а испорченная — нет', () {
    const Move move = ((row: 0, col: 1), (row: 0, col: 2));
    final json = replayToJson((seed: 7, moves: [move, move]));
    final replay = replayFromJson(json)!;
    expect(replay.seed, 7);
    expect(replay.moves, [move, move]);
    for (final broken in [
      null,
      {...json, 'seed': -1},
      {...json, 'seed': 1 << 31},
      {
        ...json,
        'moves': [
          [0, 1, 'x', 2],
        ],
      },
      {
        ...json,
        'moves': List.filled(movesPerGame + 1, [0, 1, 0, 2]),
      },
    ]) {
      expect(replayFromJson(broken), isNull, reason: '$broken');
    }
  });

  test('выше тот, у кого меньше ходов, потом больше очков', () {
    const Move move = ((row: 0, col: 1), (row: 0, col: 2));
    Result result(int moves, int score) =>
        (replay: (seed: 1, moves: List.filled(moves, move)), score: score);
    final results = [result(20, 5000), result(12, 4000), result(12, 4100)]
      ..sort(compareResults);
    expect(
      [for (final r in results) (r.replay.moves.length, r.score)],
      [(12, 4100), (12, 4000), (20, 5000)],
    );
  });
}

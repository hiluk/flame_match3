import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:match3_server/api.dart';
import 'package:match3_server/leaderboard.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const site = 'https://example.com';
final anna = 'a' * 32, boris = 'b' * 32;

Replay play(int seed) {
  final game = Match3(Random(seed));
  final moves = <Move>[];
  while (game.status == GameStatus.playing) {
    final move = validMoves(game.grid).first;
    game.swap(move.$1, move.$2);
    moves.add(move);
  }
  return (seed: seed, moves: moves);
}

Map<String, Object?> body(Replay replay, {String name = 'Анна'}) => {
  'name': name,
  ...replayToJson(replay),
};

List<Map<String, Object?>> top(Object? json) =>
    ((json! as Map<String, Object?>)['top']! as List<Object?>).cast();

void main() {
  late HttpServer server;
  late Database db;
  final client = HttpClient();
  tearDownAll(client.close);

  setUp(() async {
    db = sqlite3.openInMemory();
    final api = Api(Leaderboard(db), allowedOrigins: {site});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(api.handle);
  });
  tearDown(() async {
    await server.close(force: true);
    db.dispose();
  });

  Future<(int, Object?, HttpHeaders)> send(
    String method, {
    Object? json,
    String? player,
    String? origin,
    String path = '/api/scores',
  }) async {
    final request = await client.open(method, 'localhost', server.port, path);
    if (player != null) request.headers.set('X-Player', player);
    if (origin != null) request.headers.set('Origin', origin);
    if (json != null) request.add(utf8.encode(jsonEncode(json)));
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    return (
      response.statusCode,
      text.isEmpty ? null : jsonDecode(text),
      response.headers,
    );
  }

  test('сервер сам считает очки, а чужой идентификатор не отдаёт', () async {
    final replay = play(1);
    final (status, json, _) = await send(
      'POST',
      json: {...body(replay), 'score': 999999},
      player: anna,
    );
    expect(status, 200);
    expect(top(json), [
      {
        'rank': 1,
        'name': 'Анна',
        'score': replayScore(replay),
        'moves': replay.moves.length,
        'isYou': true,
      },
    ]);
    final (_, seen, _) = await send('GET', player: boris);
    expect(top(seen).single['isYou'], isFalse);
    expect(jsonEncode(seen), isNot(contains(anna)));
  });

  test('у игрока остаётся лучшая партия, порядок: ходы, потом очки', () async {
    final replays = [for (var seed = 0; seed < 30; seed++) play(seed)];
    Result result(Replay replay) =>
        (replay: replay, score: replayScore(replay)!);
    // Порядок в запросе SQL должен совпадать с общим правилом.
    int compare(Replay a, Replay b) => compareResults(result(a), result(b));
    for (final (i, replay) in replays.indexed) {
      await send('POST', json: body(replay), player: i.isEven ? anna : boris);
    }
    Replay best(int parity) => ([
      for (final (i, replay) in replays.indexed)
        if (i % 2 == parity) replay,
    ]..sort(compare)).first;
    final expected = [best(0), best(1)]..sort(compare);
    final (_, json, _) = await send('GET');
    expect(
      [for (final row in top(json)) (row['moves'], row['score'])],
      [for (final r in expected) (r.moves.length, replayScore(r))],
    );
  });

  test('партия без версии правил считается сыгранной по первой', () async {
    final json = body(play(1))..remove('rules');
    final (status, _, _) = await send('POST', json: json, player: anna);
    expect(status, rulesVersion == 1 ? 200 : 409);
  });

  test('имя меняется и без нового рекорда', () async {
    final replay = play(1);
    await send('POST', json: body(replay), player: anna);
    final (_, json, _) = await send(
      'POST',
      json: body(replay, name: ' Аня\n'),
      player: anna,
    );
    expect(top(json).single['name'], 'Аня');
  });

  test('игрок ниже десятого места видит свою строку', () async {
    for (var i = 0; i < 15; i++) {
      final player = i.toRadixString(16).padLeft(32, '0');
      await send('POST', json: body(play(i)), player: player);
    }
    final last = db.select(
      'SELECT player FROM results ORDER BY moves DESC, score LIMIT 1',
    );
    final (_, json, _) = await send(
      'GET',
      player: last.single['player'] as String,
    );
    expect(top(json), hasLength(11));
    expect(top(json).last, containsPair('rank', 15));
    expect(top(json).last, containsPair('isYou', true));
  });

  test('подделанные и неверные партии отклоняются', () async {
    final replay = play(1);
    final (:seed, :moves) = replay;
    final cases = <(int, Object)>[
      (422, body((seed: seed + 1, moves: moves))),
      (422, body((seed: seed, moves: moves.sublist(1)))),
      (422, body((seed: seed, moves: moves.sublist(0, 3)))),
      (
        422,
        {
          ...body(replay),
          'moves': [
            [0, 0, -1, 0],
          ],
        },
      ),
      (
        400,
        {
          ...body(replay),
          'moves': [
            [0, 0, 'x', 0],
          ],
        },
      ),
      (
        400,
        {
          ...body(replay),
          'moves': List.filled(21, [0, 0, 0, 1]),
        },
      ),
      (409, {...body(replay), 'rules': rulesVersion + 1}),
      (400, {...body(replay), 'seed': -1}),
      (400, body(replay, name: ' \u200b ')),
      (400, body(replay, name: 'я' * 17)),
      (400, 'не объект'),
      (413, body(replay, name: 'я' * 5000)),
    ];
    for (final (expected, json) in cases) {
      final (status, _, _) = await send('POST', json: json, player: anna);
      expect(status, expected, reason: '$json');
    }
    expect((await send('POST', json: body(replay))).$1, 400);
    expect((await send('GET', player: "' OR 1=1")).$1, 400);
    expect((await send('GET', path: '/')).$1, 404);
    expect(top((await send('GET')).$2), isEmpty);
  });

  test('CORS открыт только указанным сайтам', () async {
    final (status, _, headers) = await send('OPTIONS', origin: site);
    expect(status, 204);
    expect(headers.value('Access-Control-Allow-Origin'), site);
    final (_, _, other) = await send('GET', origin: 'https://evil.example');
    expect(other.value('Access-Control-Allow-Origin'), isNull);
  });
}

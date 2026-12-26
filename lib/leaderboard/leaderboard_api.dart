import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:match3_rules/match3_rules.dart';

/// Строка таблицы лидеров.
typedef Leader = ({int rank, String name, int score, int moves, bool isYou});

/// Сервер не принял партию: повторять отправку бесполезно.
class ResultRejected implements Exception {
  const ResultRejected(this.body);

  final String body;

  @override
  String toString() => 'Сервер не принял партию: $body';
}

/// Обмен записан как `[строка, столбец, строка, столбец]`.
Map<String, Object> replayToJson(Replay replay) => {
  'seed': replay.seed,
  'moves': [
    for (final (from, to) in replay.moves) [from.row, from.col, to.row, to.col],
  ],
};

/// Null, если запись испорчена.
Replay? replayFromJson(Object? json) {
  if (json case {'seed': final int seed, 'moves': final List<Object?> list}) {
    final moves = <Move>[
      for (final move in list)
        if (move case [
          final int row,
          final int col,
          final int toRow,
          final int toCol,
        ])
          ((row: row, col: col), (row: toRow, col: toCol)),
    ];
    if (moves.length == list.length) return (seed: seed, moves: moves);
  }
  return null;
}

/// Запросы к таблице лидеров, сервер лежит в папке `server`.
class LeaderboardApi {
  LeaderboardApi(this.url, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri url;
  final http.Client _client;

  static const _timeout = Duration(seconds: 10);

  Future<List<Leader>> load(String player) async => _read(
    await _client.get(url, headers: {'X-Player': player}).timeout(_timeout),
  );

  /// Очки не отправляются: сервер сам переигрывает партию.
  Future<List<Leader>> submit(
    String player,
    String name,
    Replay replay,
  ) async => _read(
    await _client
        .post(
          url,
          headers: {'X-Player': player, 'Content-Type': 'application/json'},
          body: jsonEncode({'name': name, ...replayToJson(replay)}),
        )
        .timeout(_timeout),
  );

  List<Leader> _read(http.Response response) {
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode case 400 || 422) throw ResultRejected(body);
    if (response.statusCode != 200) {
      throw http.ClientException('Ответ ${response.statusCode}', url);
    }
    if (jsonDecode(body) case {'top': final List<Object?> top}) {
      return [for (final row in top) _leader(row)];
    }
    throw FormatException('Нет таблицы в ответе', body);
  }

  static Leader _leader(Object? json) => switch (json) {
    {
      'rank': final int rank,
      'name': final String name,
      'score': final int score,
      'moves': final int moves,
      'isYou': final bool isYou,
    } =>
      (rank: rank, name: name, score: score, moves: moves, isYou: isYou),
    _ => throw FormatException('Неверная строка таблицы', json),
  };
}

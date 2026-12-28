import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';

import 'leaderboard.dart';

const _maxBody = 4096;

final _playerId = RegExp(r'^[0-9a-f]{32}$');

class _BadRequest implements Exception {
  const _BadRequest(this.message, [this.status = HttpStatus.badRequest]);

  final String message;
  final int status;
}

/// `GET /api/scores` отдаёт таблицу, `POST /api/scores` принимает партию.
/// Свой идентификатор игрок присылает в заголовке `X-Player`. Наружу он
/// не отдаётся: кто его знает, тот может переименовать игрока.
class Api {
  Api(this._leaderboard, {this.allowedOrigins = const {}});

  final Leaderboard _leaderboard;

  /// Сайты, которым браузер разрешит обращаться к API с другого адреса.
  final Set<String> allowedOrigins;

  Future<void> handle(HttpRequest request) async {
    final response = request.response;
    _allowOrigin(request);
    try {
      if (request.uri.path != '/api/scores') {
        throw const _BadRequest('Нет такого адреса', HttpStatus.notFound);
      }
      switch (request.method) {
        case 'OPTIONS':
          response.statusCode = HttpStatus.noContent;
        case 'GET':
          _send(response, player: _player(request));
        case 'POST':
          final player = _player(request);
          if (player == null) throw const _BadRequest('Нужен X-Player');
          final (name, replay) = await _readResult(request);
          final accepted = _leaderboard.submit(
            player: player,
            name: name,
            replay: replay,
          );
          if (!accepted) {
            throw const _BadRequest(
              'Партия не переигрывается',
              HttpStatus.unprocessableEntity,
            );
          }
          _send(response, player: player);
        default:
          throw const _BadRequest(
            'Метод не поддерживается',
            HttpStatus.methodNotAllowed,
          );
      }
    } on _BadRequest catch (error) {
      response.statusCode = error.status;
      _write(response, {'error': error.message});
    } on Object catch (error, stackTrace) {
      stderr.writeln('$error\n$stackTrace');
      response.statusCode = HttpStatus.internalServerError;
      _write(response, {'error': 'Ошибка сервера'});
    }
    await response.close();
  }

  void _allowOrigin(HttpRequest request) {
    final headers = request.response.headers..add('Vary', 'Origin');
    final origin = request.headers.value('Origin');
    if (!allowedOrigins.contains(origin)) return;
    headers
      ..set('Access-Control-Allow-Origin', origin!)
      ..set('Access-Control-Allow-Methods', 'GET, POST')
      ..set('Access-Control-Allow-Headers', 'Content-Type, X-Player')
      ..set('Access-Control-Max-Age', '86400');
  }

  String? _player(HttpRequest request) {
    final player = request.headers.value('X-Player');
    if (player != null && !_playerId.hasMatch(player)) {
      throw const _BadRequest('Неверный X-Player');
    }
    return player;
  }

  Future<(String, Replay)> _readResult(HttpRequest request) async {
    final bytes = <int>[];
    await for (final chunk in request.timeout(
      const Duration(seconds: 10),
      onTimeout: (_) =>
          throw const _BadRequest('Долгий запрос', HttpStatus.requestTimeout),
    )) {
      bytes.addAll(chunk);
      if (bytes.length > _maxBody) {
        throw const _BadRequest(
          'Слишком длинный запрос',
          HttpStatus.requestEntityTooLarge,
        );
      }
    }
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const _BadRequest('Нужен JSON');
    }
    if (body
        case {'name': final String rawName} &&
            final Map<Object?, Object?> body) {
      final name = playerName(rawName);
      if (name == null) {
        throw const _BadRequest('Имя — от 1 до $maxNameLength знаков');
      }
      if (!hasSameRules(body)) {
        throw const _BadRequest(
          'У сервера другая версия правил',
          HttpStatus.conflict,
        );
      }
      final replay = replayFromJson(body);
      if (replay == null) throw const _BadRequest('Неверная запись партии');
      return (name, replay);
    }
    throw const _BadRequest('Нужны name, seed и moves');
  }

  void _send(HttpResponse response, {String? player}) => _write(response, {
    'top': [
      for (final entry in _leaderboard.top(player: player))
        {
          'rank': entry.rank,
          'name': entry.name,
          'score': entry.score,
          'moves': entry.moves,
          'isYou': entry.isYou,
        },
    ],
  });

  void _write(HttpResponse response, Map<String, Object?> json) => response
    ..headers.contentType = ContentType.json
    ..headers.set('Cache-Control', 'no-store')
    ..write(jsonEncode(json));
}

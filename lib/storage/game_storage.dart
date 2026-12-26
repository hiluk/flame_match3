import 'dart:convert';
import 'dart:math';

import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Всё, что игра помнит между запусками. Без хранилища, например в приватном
/// окне, помнит только до закрытия.
class GameStorage {
  GameStorage([this._prefs])
    : player = _prefs?.getString(_playerKey) ?? _newPlayer(),
      _best = _readBest(_prefs?.getString(_bestKey)) {
    _write(_playerKey, player);
  }

  static const _playerKey = 'match3.player', _nameKey = 'match3.name';
  static const _bestKey = 'match3.best', _skinKey = 'match3.skin';

  final SharedPreferencesWithCache? _prefs;

  /// Секрет игрока: по нему сервер узнаёт, чью строку обновить.
  final String player;

  Result? _best;

  static Future<GameStorage> open() async => GameStorage(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {_playerKey, _nameKey, _bestKey, _skinKey},
      ),
    ),
  );

  String? get name => playerName(_prefs?.getString(_nameKey) ?? '');

  void saveName(String name) => _write(_nameKey, name);

  String? get skin => _prefs?.getString(_skinKey);

  void saveSkin(String skin) => _write(_skinKey, skin);

  /// Рекорд игрока. Порядок тот же, что в таблице лидеров.
  Result? get best => _best;

  /// Запоминает партию, если она лучше рекорда. Возвращает, побит ли он.
  bool offerBest(Result result) {
    final best = _best;
    if (best != null && compareResults(result, best) >= 0) return false;
    _best = result;
    _write(_bestKey, jsonEncode(replayToJson(result.replay)));
    return true;
  }

  void forgetBest() {
    _best = null;
    _prefs?.remove(_bestKey).ignore();
  }

  void _write(String key, String value) =>
      _prefs?.setString(key, value).ignore();

  static String _newPlayer() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Счёт не хранится: он получается, если переиграть партию.
  static Result? _readBest(String? text) {
    if (text == null) return null;
    try {
      final replay = replayFromJson(jsonDecode(text));
      final score = replay == null ? null : replayScore(replay);
      return score == null ? null : (replay: replay!, score: score);
    } on FormatException {
      return null;
    }
  }
}

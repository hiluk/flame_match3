import 'dart:convert';
import 'dart:math';

import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Всё, что игра помнит между запусками. Без хранилища, например в приватном
/// окне, помнит только до закрытия.
class GameStorage {
  GameStorage([this._prefs])
    : player = _prefs?.getString(_playerKey) ?? _newPlayer(),
      _best = _readBest(_prefs?.getString(_bestKey)),
      _stars = _readStars(_prefs?.getStringList(_starsKey)) {
    _write(_playerKey, player);
  }

  static const _playerKey = 'match3.player', _nameKey = 'match3.name';
  static const _bestKey = 'match3.best', _skinKey = 'match3.skin';
  static const _starsKey = 'match3.stars';

  final SharedPreferencesWithCache? _prefs;

  /// Секрет игрока: по нему сервер узнаёт, чью строку обновить.
  final String player;

  Result? _best;
  final List<int> _stars;

  static Future<GameStorage> open() async => GameStorage(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {_playerKey, _nameKey, _bestKey, _skinKey, _starsKey},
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

  /// Звёзды открытых ранее уровней по порядку, ноль — уровень пропущен.
  /// Первый уровень, которого здесь нет, открыт и ждёт победы.
  List<int> get stars => List.unmodifiable(_stars);

  /// Запоминает звёзды за уровень [level], если их стало больше.
  void saveStars(int level, int stars) {
    if (level == _stars.length) {
      _stars.add(stars);
    } else {
      _stars[level] = max(_stars[level], stars);
    }
    _prefs?.setStringList(_starsKey, [
      for (final stars in _stars) '$stars',
    ]).ignore();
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

  /// Испорченная запись обрывает список: дальше уровни закрыты.
  static List<int> _readStars(List<String>? texts) => [
    for (final text in (texts ?? const <String>[]).take(levels.length))
      int.tryParse(text)?.clamp(0, 3),
  ].takeWhile((stars) => stars != null).nonNulls.toList();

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

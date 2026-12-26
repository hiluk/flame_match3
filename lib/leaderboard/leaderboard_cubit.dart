import 'dart:convert';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'leaderboard_api.dart';

/// Законченная партия и её счёт.
typedef Result = ({Replay replay, int score});

/// Столько же знаков разрешает сервер.
const maxNameLength = 16;

enum LeaderboardStatus { loading, ready, failed }

class LeaderboardState {
  const LeaderboardState({
    this.status = LeaderboardStatus.loading,
    this.top = const [],
    this.name,
  });

  final LeaderboardStatus status;

  /// Первые места и строка игрока, если он ниже.
  final List<Leader> top;

  /// Имя, под которым игрок согласился попасть в таблицу.
  final String? name;

  LeaderboardState copyWith({
    LeaderboardStatus? status,
    List<Leader>? top,
    String? name,
  }) => LeaderboardState(
    status: status ?? this.status,
    top: top ?? this.top,
    name: name ?? this.name,
  );
}

/// Таблица лидеров. Пока игрок не назвал имя, на сервер ничего не уходит:
/// лучшая партия ждёт. Не ушедшая из-за сбоя отправится со следующим запросом.
class LeaderboardCubit extends Cubit<LeaderboardState> {
  LeaderboardCubit(this._api, [this._storage])
    : _player = _storage?.getString(_playerKey) ?? _newPlayer(),
      super(LeaderboardState(name: _storage?.getString(_nameKey))) {
    _storage?.setString(_playerKey, _player).ignore();
    _best = _unsent = _readBest(_storage);
  }

  static const _playerKey = 'match3.player', _nameKey = 'match3.name';
  static const _bestKey = 'match3.best';

  final LeaderboardApi _api;
  final SharedPreferencesWithCache? _storage;

  /// Секрет игрока: по нему сервер узнаёт, чью строку обновить.
  final String _player;

  /// Лучшая партия. Хранится и после отправки: с ней уходит новое имя.
  Result? _best;

  /// Партия, которую сервер ещё не подтвердил. После запуска это снова лучшая:
  /// повторная отправка ничего не портит.
  Result? _unsent;

  /// Номер последнего запроса: ответы на прежние уже неинтересны.
  var _request = 0;

  static Future<SharedPreferencesWithCache> openStorage() =>
      SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: {_playerKey, _nameKey, _bestKey},
        ),
      );

  static String _newPlayer() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  static Result? _readBest(SharedPreferencesWithCache? storage) {
    final text = storage?.getString(_bestKey);
    if (text == null) return null;
    try {
      final replay = replayFromJson(jsonDecode(text));
      final score = replay == null ? null : replayScore(replay);
      return score == null ? null : (replay: replay!, score: score);
    } on FormatException {
      return null;
    }
  }

  /// Запоминает законченную партию, если она лучшая, и отправляет её,
  /// если имя известно.
  Future<void> finishGame(Replay replay, int score) async {
    final result = (replay: replay, score: score);
    final best = _best;
    if (best == null || _isBetter(result, best)) {
      _best = _unsent = result;
      _storage?.setString(_bestKey, jsonEncode(replayToJson(replay))).ignore();
    }
    if (state.name != null) await refresh();
  }

  /// Порядок тот же, что на сервере: меньше ходов, потом больше очков.
  static bool _isBetter(Result result, Result than) {
    final fewer = than.replay.moves.length - result.replay.moves.length;
    return fewer != 0 ? fewer > 0 : result.score > than.score;
  }

  /// Пустое имя не принимается.
  Future<void> rename(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _unsent = _best;
    emit(state.copyWith(name: trimmed));
    _storage?.setString(_nameKey, trimmed).ignore();
    await refresh();
  }

  /// Отправляет ждущую партию, а если её нет, только обновляет таблицу.
  Future<void> refresh() async {
    final request = ++_request;
    final unsent = _unsent;
    final name = state.name;
    emit(state.copyWith(status: LeaderboardStatus.loading));
    try {
      final List<Leader> top;
      if (unsent != null && name != null) {
        top = await _submit(unsent, name);
      } else {
        top = await _api.load(_player);
      }
      if (isClosed) return;
      if (request == _request) {
        emit(state.copyWith(status: LeaderboardStatus.ready, top: top));
      }
    } catch (error, stackTrace) {
      if (isClosed) return;
      addError(error, stackTrace);
      if (request == _request) {
        emit(state.copyWith(status: LeaderboardStatus.failed));
      }
    }
  }

  Future<List<Leader>> _submit(Result result, String name) async {
    try {
      final top = await _api.submit(_player, name, result.replay);
      // Пока шёл ответ, могли смениться и партия, и имя.
      if (_unsent == result && state.name == name) _unsent = null;
      return top;
    } on ResultRejected {
      if (_unsent == result) _unsent = null;
      if (_best == result) {
        _best = null;
        _storage?.remove(_bestKey).ignore();
      }
      rethrow;
    }
  }
}

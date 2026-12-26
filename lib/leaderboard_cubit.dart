import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'leaderboard_api.dart';

/// Столько же знаков разрешает сервер.
const maxNameLength = 16;

enum LeaderboardStatus { loading, ready, failed }

class LeaderboardState {
  const LeaderboardState({
    this.status = LeaderboardStatus.loading,
    this.top = const [],
    this.name,
    this.hasUnsent = false,
  });

  final LeaderboardStatus status;

  /// Первые места и строка игрока, если он ниже.
  final List<Leader> top;

  /// Имя, под которым игрок согласился попасть в таблицу.
  final String? name;

  /// Есть ли партия, которая ещё не дошла до сервера.
  final bool hasUnsent;

  LeaderboardState copyWith({
    LeaderboardStatus? status,
    List<Leader>? top,
    String? name,
    bool? hasUnsent,
  }) => LeaderboardState(
    status: status ?? this.status,
    top: top ?? this.top,
    name: name ?? this.name,
    hasUnsent: hasUnsent ?? this.hasUnsent,
  );
}

/// Таблица лидеров. Пока игрок не назвал имя, на сервер ничего не уходит:
/// лучшая партия ждёт. Не ушедшая из-за сбоя отправится со следующим запросом.
class LeaderboardCubit extends Cubit<LeaderboardState> {
  LeaderboardCubit(this._api, [this._storage])
    : _player = _storage?.getString(_playerKey) ?? _newPlayer(),
      super(LeaderboardState(name: _storage?.getString(_nameKey))) {
    _storage?.setString(_playerKey, _player).ignore();
  }

  static const _playerKey = 'match3.player', _nameKey = 'match3.name';

  final LeaderboardApi _api;
  final SharedPreferencesWithCache? _storage;

  /// Секрет игрока: по нему сервер узнаёт, чью строку обновить.
  final String _player;

  ({Replay replay, int score})? _unsent;

  /// Номер последнего запроса: ответы на прежние уже неинтересны.
  var _request = 0;

  static Future<SharedPreferencesWithCache> openStorage() =>
      SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: {_playerKey, _nameKey},
        ),
      );

  static String _newPlayer() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Запоминает законченную партию и отправляет её, если имя известно.
  Future<void> finishGame(Replay replay, int score) async {
    final unsent = _unsent;
    if (unsent == null || _isBetter(replay, score, unsent)) {
      _unsent = (replay: replay, score: score);
      emit(state.copyWith(hasUnsent: true));
    }
    if (state.name != null) await refresh();
  }

  /// Порядок тот же, что на сервере: меньше ходов, потом больше очков.
  static bool _isBetter(
    Replay replay,
    int score,
    ({Replay replay, int score}) than,
  ) {
    final fewer = than.replay.moves.length - replay.moves.length;
    return fewer != 0 ? fewer > 0 : score > than.score;
  }

  /// Пустое имя не принимается.
  Future<void> rename(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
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

  Future<List<Leader>> _submit(
    ({Replay replay, int score}) unsent,
    String name,
  ) async {
    void forget() {
      // Пока шёл ответ, могла закончиться партия лучше.
      if (isClosed || _unsent != unsent) return;
      _unsent = null;
      emit(state.copyWith(hasUnsent: false));
    }

    try {
      final top = await _api.submit(_player, name, unsent.replay);
      forget();
      return top;
    } on ResultRejected {
      forget();
      rethrow;
    }
  }
}

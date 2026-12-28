import 'package:bloc/bloc.dart';
import 'package:match3_rules/leaderboard_rules.dart';

import '../storage/game_storage.dart';
import 'leaderboard_api.dart';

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
  LeaderboardCubit(this._api, this._storage)
    : _unsent = _storage.best,
      super(LeaderboardState(name: _storage.name));

  final LeaderboardApi _api;
  final GameStorage _storage;

  /// Партия, которую сервер ещё не подтвердил. После запуска это снова лучшая:
  /// повторная отправка ничего не портит.
  Result? _unsent;

  /// Номер последнего запроса: ответы на прежние уже неинтересны.
  var _request = 0;

  /// Законченная партия. Если она стала рекордом, её надо отправить.
  Future<void> finishGame(Result result) async {
    if (_storage.best == result) _unsent = result;
    if (state.name != null) await refresh();
  }

  /// Имя, которое не примет сервер, не меняет ничего.
  Future<void> rename(String raw) async {
    final name = playerName(raw);
    if (name == null) return;
    _unsent = _storage.best;
    emit(state.copyWith(name: name));
    _storage.saveName(name);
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
        top = await _api.load(_storage.player);
      }
      if (isClosed) return;
      if (request == _request) {
        emit(state.copyWith(status: LeaderboardStatus.ready, top: top));
      }
    } on Object catch (error, stackTrace) {
      if (isClosed) return;
      addError(error, stackTrace);
      if (request == _request) {
        emit(state.copyWith(status: LeaderboardStatus.failed));
      }
    }
  }

  Future<List<Leader>> _submit(Result result, String name) async {
    try {
      final top = await _api.submit(_storage.player, name, result.replay);
      // Пока шёл ответ, могли смениться и партия, и имя.
      if (_unsent == result && state.name == name) _unsent = null;
      return top;
    } on ResultRejected {
      if (_unsent == result) _unsent = null;
      if (_storage.best == result) _storage.forgetBest();
      rethrow;
    }
  }
}

import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';

import '../storage/game_storage.dart';

/// Стадия партии глазами игрока. На [resolving] сцена проигрывает ход,
/// и ввод закрыт.
enum GamePhase {
  playing,
  resolving,
  won,
  lost;

  bool get isOver => this == won || this == lost;
}

/// Ход, который сцена должна проиграть: какие фишки поменялись
/// и что из этого вышло. Без звеньев фишки возвращаются на места.
typedef Turn = ({Gem first, Gem second, List<CascadeStep> steps});

/// То, что игрок видит сейчас. Правила считают ход сразу целиком,
/// а счёт, заряд и поле здесь меняются вслед за показанными звеньями.
class GameState {
  const GameState({
    required this.phase,
    required this.grid,
    required this.movesLeft,
    required this.score,
    required this.charge,
    required this.replay,
    this.level,
    this.toCollect = const {},
    this.ice = const {},
    this.canSkip = false,
    this.turn,
    this.best,
    this.isRecord = false,
    this.muted = false,
  });

  /// Номер уровня с нуля. Null — партия на рекорд.
  final int? level;

  final GamePhase phase;
  final List<List<Gem>> grid;
  final int movesLeft;
  final int score;
  final int charge;

  /// Что осталось собрать и растопить.
  final Map<GemColor, int> toCollect;
  final Map<Cell, int> ice;

  /// Можно ли открыть следующий уровень без победы.
  final bool canSkip;

  /// Запись партии, по ней сервер проверяет счёт.
  final Replay replay;

  /// Последний ход партии, null до первого обмена.
  final Turn? turn;

  /// Рекорд игрока, null до первой законченной партии.
  final Result? best;

  /// Побит ли рекорд в законченной партии.
  final bool isRecord;
  final bool muted;

  /// Условия партии.
  Level get rules => switch (level) {
    final level? => levels[level],
    null => Level.record,
  };

  /// Следующий уровень, null после последнего и в партии на рекорд.
  int? get nextLevel => switch (level) {
    final level? when level + 1 < levels.length => level + 1,
    _ => null,
  };

  /// Звёзды за партию, ноль без победы.
  int get stars => phase == GamePhase.won ? rules.stars(movesLeft) : 0;

  /// Итог партии, null, пока она идёт.
  Result? get result => phase.isOver ? (replay: replay, score: score) : null;

  GameState copyWith({
    GamePhase? phase,
    List<List<Gem>>? grid,
    int? movesLeft,
    int? score,
    int? charge,
    Map<GemColor, int>? toCollect,
    Map<Cell, int>? ice,
    bool? canSkip,
    Replay? replay,
    Turn? turn,
    Result? best,
    bool? isRecord,
    bool? muted,
  }) => GameState(
    level: level,
    phase: phase ?? this.phase,
    grid: grid ?? this.grid,
    movesLeft: movesLeft ?? this.movesLeft,
    score: score ?? this.score,
    charge: charge ?? this.charge,
    toCollect: toCollect ?? this.toCollect,
    ice: ice ?? this.ice,
    canSkip: canSkip ?? this.canSkip,
    replay: replay ?? this.replay,
    turn: turn ?? this.turn,
    best: best ?? this.best,
    isRecord: isRecord ?? this.isRecord,
    muted: muted ?? this.muted,
  );
}

sealed class GameEvent {
  const GameEvent();
}

/// Игрок меняет местами соседние фишки.
class SwapRequested extends GameEvent {
  const SwapRequested(this.from, this.to);

  final Cell from;
  final Cell to;
}

/// Сцена начала показывать звено каскада.
class StepShown extends GameEvent {
  const StepShown(this.step);

  final CascadeStep step;
}

/// Сцена доиграла ход до конца.
class TurnShown extends GameEvent {
  const TurnShown();
}

class RestartRequested extends GameEvent {
  const RestartRequested();
}

/// Начать уровень [level] или партию на рекорд, если он null.
class GameStarted extends GameEvent {
  const GameStarted(this.level);

  final int? level;
}

/// Открыть следующий уровень без победы и начать его.
class LevelSkipped extends GameEvent {
  const LevelSkipped();
}

class SoundToggled extends GameEvent {
  const SoundToggled();
}

class GameBloc extends Bloc<GameEvent, GameState> {
  GameBloc(GameStorage storage, {Random? rng, int? level})
    : this._(storage, rng ?? Random(), level);

  GameBloc._(GameStorage storage, Random rng, int? level)
    : this._start(storage, rng, level, _newSeed(rng));

  GameBloc._start(GameStorage storage, Random rng, int? level, int seed)
    : this._play(storage, rng, level, seed, _newModel(level, seed));

  GameBloc._play(this._storage, this._rng, int? level, int seed, this._model)
    : super(_newGame(_model, level, seed, best: _storage.best)) {
    on<SwapRequested>(_onSwapRequested);
    on<StepShown>(_onStepShown);
    on<TurnShown>(_onTurnShown);
    on<RestartRequested>(_onRestartRequested);
    on<GameStarted>(_onGameStarted);
    on<LevelSkipped>(_onLevelSkipped);
    on<SoundToggled>(
      (event, emit) => emit(state.copyWith(muted: !state.muted)),
    );
  }

  final GameStorage _storage;

  /// Раздаёт зёрна: у каждой партии своё, чтобы её можно было переиграть.
  final Random _rng;
  Match3 _model;

  /// Поражения подряд на текущем уровне.
  var _losses = 0;

  static const _lossesToSkip = 2;

  /// Итоги законченных партий на рекорд, каждый один раз. Уровни сюда
  /// не входят: сервер переиграл бы их по другим правилам и отклонил.
  Stream<Result> get results => stream
      .map((state) => state.level == null ? state.result : null)
      .distinct()
      .where((result) => result != null)
      .cast<Result>();

  /// Звёзды открытых ранее уровней по порядку.
  List<int> get stars => _storage.stars;

  static int _newSeed(Random rng) => rng.nextInt(1 << 31);

  static Match3 _newModel(int? level, int seed) =>
      Match3(Random(seed), level == null ? Level.record : levels[level]);

  static GameState _newGame(
    Match3 model,
    int? level,
    int seed, {
    Result? best,
    bool muted = false,
  }) => GameState(
    level: level,
    phase: GamePhase.playing,
    grid: model.grid,
    movesLeft: model.movesLeft,
    score: model.score,
    charge: model.charge,
    toCollect: model.toCollect,
    ice: model.ice,
    replay: (seed: seed, moves: const []),
    best: best,
    muted: muted,
  );

  void _onSwapRequested(SwapRequested event, Emitter<GameState> emit) {
    if (state.phase != GamePhase.playing) return;
    final SwapRequested(:from, :to) = event;
    final first = state.grid[from.row][from.col];
    final second = state.grid[to.row][to.col];
    final steps = _model.swap(from, to);
    final (:seed, :moves) = state.replay;
    emit(
      state.copyWith(
        phase: GamePhase.resolving,
        movesLeft: _model.movesLeft,
        replay: (
          seed: seed,
          moves: [...moves, if (steps.isNotEmpty) (from, to)],
        ),
        turn: (first: first, second: second, steps: steps),
      ),
    );
  }

  void _onStepShown(StepShown event, Emitter<GameState> emit) {
    if (state.phase != GamePhase.resolving) return;
    final CascadeStep(:grid, :score, :charge, :toCollect, :ice) = event.step;
    emit(
      state.copyWith(
        grid: grid,
        score: score,
        charge: charge,
        toCollect: toCollect,
        ice: ice,
      ),
    );
  }

  void _onTurnShown(TurnShown event, Emitter<GameState> emit) {
    if (state.phase != GamePhase.resolving) return;
    final phase = switch (_model.status) {
      GameStatus.playing => GamePhase.playing,
      GameStatus.won => GamePhase.won,
      GameStatus.lost => GamePhase.lost,
    };
    final shown = state.copyWith(phase: phase);
    final result = shown.result;
    if (result == null) return emit(shown);
    if (shown.level case final level?) return _finishLevel(shown, level, emit);
    final isRecord = _storage.offerBest(result);
    emit(shown.copyWith(best: _storage.best, isRecord: isRecord));
  }

  void _onRestartRequested(RestartRequested event, Emitter<GameState> emit) {
    if (state.phase.isOver) _start(state.level, emit);
  }

  void _onGameStarted(GameStarted event, Emitter<GameState> emit) {
    // Сцена ещё проигрывает ход прежней партии.
    if (state.phase == GamePhase.resolving) return;
    if (event.level case final level? when level > _storage.stars.length) {
      return;
    }
    _losses = 0;
    _start(event.level, emit);
  }

  void _onLevelSkipped(LevelSkipped event, Emitter<GameState> emit) {
    if (!state.canSkip) return;
    _storage.saveStars(state.level!, 0);
    _losses = 0;
    _start(state.nextLevel, emit);
  }

  void _start(int? level, Emitter<GameState> emit) {
    final seed = _newSeed(_rng);
    _model = _newModel(level, seed);
    emit(
      _newGame(_model, level, seed, best: _storage.best, muted: state.muted),
    );
  }

  void _finishLevel(GameState shown, int level, Emitter<GameState> emit) {
    if (shown.phase == GamePhase.won) {
      _losses = 0;
      _storage.saveStars(level, shown.stars);
      return emit(shown);
    }
    _losses++;
    final isLocked = shown.nextLevel != null && level == _storage.stars.length;
    emit(shown.copyWith(canSkip: isLocked && _losses >= _lossesToSkip));
  }
}

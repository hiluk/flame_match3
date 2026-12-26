import 'dart:math';

import 'package:bloc/bloc.dart';

import 'package:match3_rules/match3_rules.dart';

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
    this.turn,
    this.best = 0,
    this.isRecord = false,
    this.muted = false,
  });

  final GamePhase phase;
  final List<List<Gem>> grid;
  final int movesLeft;
  final int score;
  final int charge;

  /// Запись партии, по ней сервер проверяет счёт.
  final Replay replay;

  /// Последний ход партии, null до первого обмена.
  final Turn? turn;

  /// Лучший счёт с момента запуска игры.
  final int best;

  /// Побит ли рекорд в законченной партии.
  final bool isRecord;
  final bool muted;

  GameState copyWith({
    GamePhase? phase,
    List<List<Gem>>? grid,
    int? movesLeft,
    int? score,
    int? charge,
    Replay? replay,
    Turn? turn,
    int? best,
    bool? isRecord,
    bool? muted,
  }) => GameState(
    phase: phase ?? this.phase,
    grid: grid ?? this.grid,
    movesLeft: movesLeft ?? this.movesLeft,
    score: score ?? this.score,
    charge: charge ?? this.charge,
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

class SoundToggled extends GameEvent {
  const SoundToggled();
}

class GameBloc extends Bloc<GameEvent, GameState> {
  GameBloc({Random? rng}) : this._(rng ?? Random());

  GameBloc._(Random rng) : this._start(rng, _newSeed(rng));

  GameBloc._start(Random rng, int seed)
    : this._play(rng, seed, Match3(Random(seed)));

  GameBloc._play(this._rng, int seed, this._model)
    : super(_newGame(_model, seed)) {
    on<SwapRequested>(_onSwapRequested);
    on<StepShown>(_onStepShown);
    on<TurnShown>(_onTurnShown);
    on<RestartRequested>(_onRestartRequested);
    on<SoundToggled>(
      (event, emit) => emit(state.copyWith(muted: !state.muted)),
    );
  }

  /// Раздаёт зёрна: у каждой партии своё, чтобы её можно было переиграть.
  final Random _rng;
  Match3 _model;

  static int _newSeed(Random rng) => rng.nextInt(1 << 31);

  static GameState _newGame(
    Match3 model,
    int seed, {
    int best = 0,
    bool muted = false,
  }) => GameState(
    phase: GamePhase.playing,
    grid: model.grid,
    movesLeft: model.movesLeft,
    score: model.score,
    charge: model.charge,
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
    final CascadeStep(:grid, :score, :charge) = event.step;
    emit(state.copyWith(grid: grid, score: score, charge: charge));
  }

  void _onTurnShown(TurnShown event, Emitter<GameState> emit) {
    if (state.phase != GamePhase.resolving) return;
    final phase = switch (_model.status) {
      GameStatus.playing => GamePhase.playing,
      GameStatus.won => GamePhase.won,
      GameStatus.lost => GamePhase.lost,
    };
    emit(
      phase.isOver
          ? state.copyWith(
              phase: phase,
              best: max(state.best, state.score),
              isRecord: state.score > state.best,
            )
          : state.copyWith(phase: phase),
    );
  }

  void _onRestartRequested(RestartRequested event, Emitter<GameState> emit) {
    if (!state.phase.isOver) return;
    final seed = _newSeed(_rng);
    _model = Match3(Random(seed));
    emit(_newGame(_model, seed, best: state.best, muted: state.muted));
  }
}

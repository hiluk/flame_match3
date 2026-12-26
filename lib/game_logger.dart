import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';

import 'game_bloc.dart';
import 'package:match3_rules/match3_rules.dart';

/// Пишет ход партии: обмены, звенья каскада, очки, заряд и итог.
/// Ход попадает в лог целиком в момент обмена, до анимаций.
class GameLogger extends BlocObserver {
  const GameLogger({this.write = _print});

  final void Function(String line) write;

  void log(String message) => write('[match3] $message');

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    super.onCreate(bloc);
    if (bloc is GameBloc) _logStart(bloc.state);
  }

  @override
  void onTransition(
    Bloc<dynamic, dynamic> bloc,
    Transition<dynamic, dynamic> transition,
  ) {
    super.onTransition(bloc, transition);
    if (bloc is! GameBloc) return;
    final before = transition.currentState as GameState;
    final after = transition.nextState as GameState;
    switch (transition.event) {
      case SwapRequested(:final from, :final to):
        _logTurn(from, to, before, after);
      case TurnShown() when after.phase.isOver:
        _logEnd(after);
      case RestartRequested():
        _logStart(after);
    }
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    log('Ошибка: $error\n$stackTrace');
    super.onError(bloc, error, stackTrace);
  }

  void _logStart(GameState state) => log(
    'Новая партия: зерно ${state.replay.seed}, цель $goalScore, ходов ${state.movesLeft}, '
    'заряд ${state.charge}/$chargeGoal',
  );

  void _logTurn(Cell from, Cell to, GameState before, GameState after) {
    final (:first, :second, :steps) = after.turn!;
    final swap = '${_cell(from)} ${_gem(first)} ↔ ${_cell(to)} ${_gem(second)}';
    if (steps.isEmpty) {
      log('Обмен $swap: совпадения нет, ход не потрачен');
      return;
    }
    log('Ход ${movesPerGame - after.movesLeft}: $swap');
    var score = before.score;
    for (final step in steps) {
      log('  ${_step(step, gained: step.score - score)}');
      score = step.score;
    }
    log(
      '  Итог хода: +${score - before.score}, счёт $score/$goalScore, '
      'осталось ходов ${after.movesLeft}',
    );
  }

  void _logEnd(GameState state) => log(
    '${state.phase == GamePhase.won ? 'Победа' : 'Поражение'}: '
    'счёт ${state.score}/$goalScore, '
    'сделано ходов ${movesPerGame - state.movesLeft}',
  );

  String _step(CascadeStep step, {required int gained}) {
    final fired = step.removed.where((gem) => gem.bonus != null);
    return [
      switch (step) {
        CascadeStep(effect: final effect?) => 'Заряд, ${_effects[effect]}',
        CascadeStep(chain: 0) => 'Ходов нет, поле перемешано',
        _ => 'Звено',
      },
      if (step.chain > 0) ...[
        'множитель ×${step.chain}',
        'убрано ${step.removed.length}',
        '+$gained',
      ],
      if (step.chain > 0 && fired.isNotEmpty)
        'сработали: ${fired.map(_gem).join(', ')}',
      if (step.created.isNotEmpty)
        'появились: ${step.created.keys.map(_gem).join(', ')}',
      'заряд ${step.charge}/$chargeGoal',
    ].join('; ');
  }
}

const _effects = {
  ChargeEffect.blast: 'взрыв 3×3',
  ChargeEffect.color: 'один цвет',
  ChargeEffect.bonuses: 'три бонуса',
};

/// Строка и столбец с единицы, от левого верхнего угла.
String _cell(Cell cell) => '(${cell.row + 1},${cell.col + 1})';

String _gem(Gem gem) => switch (gem.bonus) {
  null => gem.color.name,
  final bonus => '${gem.color.name}+${bonus.name}',
};

void _print(String line) => debugPrint(line);

import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:flame_match3/game/game_bloc.dart';
import 'package:flame_match3/game/game_logger.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:match3_rules/match3_rules.dart';

void main() {
  late List<String> lines;
  late GameBloc bloc;

  setUp(() {
    lines = [];
    final previous = Bloc.observer;
    Bloc.observer = GameLogger(write: lines.add);
    addTearDown(() => Bloc.observer = previous);
    bloc = GameBloc(GameStorage(), rng: Random(3));
    addTearDown(() => bloc.close());
  });

  Future<void> send(GameEvent event) async {
    bloc.add(event);
    await pumpEventQueue();
  }

  test('новая партия пишет цель, ходы и заряд', () {
    expect(lines, [
      '[match3] Новая партия: зерно ${bloc.state.replay.seed}, цель $goalScore, ходов $movesPerGame, '
          'заряд $startCharge/$chargeGoal',
    ]);
  });

  test('в логе хода есть каждое звено, а сумма очков сходится', () async {
    while (!bloc.state.phase.isOver) {
      lines.clear();
      final before = bloc.state.score;
      final (from, to) = validMoves(bloc.state.grid).first;
      await send(SwapRequested(from, to));
      final steps = bloc.state.turn!.steps;
      final number = movesPerGame - bloc.state.movesLeft;

      // Заголовок хода, звенья и итог.
      expect(lines, hasLength(steps.length + 2));
      expect(lines.first, startsWith('[match3] Ход $number: '));
      final gained = [
        for (final line in lines.sublist(1, lines.length - 1))
          if (RegExp(r'; \+(\d+)').firstMatch(line) case final match?)
            int.parse(match[1]!),
      ];
      final score = steps.last.score;
      expect(gained.fold(0, (sum, points) => sum + points), score - before);
      expect(
        lines.last,
        contains('+${score - before}, счёт $score/$goalScore'),
      );

      lines.clear();
      for (final step in steps) {
        await send(StepShown(step));
      }
      expect(lines, isEmpty);
      await send(const TurnShown());
    }
    final result = bloc.state.phase == GamePhase.won ? 'Победа' : 'Поражение';
    expect(lines.single, startsWith('[match3] $result: '));

    lines.clear();
    await send(const RestartRequested());
    expect(lines.single, startsWith('[match3] Новая партия: '));
  });

  test('обмен без совпадения отмечен как непотраченный ход', () async {
    final valid = validMoves(bloc.state.grid);
    final (from, to) = [
      for (var row = 0; row < boardSize; row++)
        for (var col = 0; col < boardSize - 1; col++)
          ((row: row, col: col), (row: row, col: col + 1)),
    ].firstWhere((move) => !valid.contains(move));
    lines.clear();
    await send(SwapRequested(from, to));
    expect(lines.single, endsWith('совпадения нет, ход не потрачен'));
  });
}

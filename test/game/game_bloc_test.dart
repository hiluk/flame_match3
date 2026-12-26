import 'dart:math';

import 'package:flame_match3/game/game_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:match3_rules/match3_rules.dart';

void main() {
  late GameBloc bloc;

  setUp(() => bloc = GameBloc(rng: Random(3)));
  tearDown(() => bloc.close());

  Future<GameState> send(GameEvent event) async {
    bloc.add(event);
    await pumpEventQueue();
    return bloc.state;
  }

  Future<GameState> swapAny() {
    final (from, to) = validMoves(bloc.state.grid).first;
    return send(SwapRequested(from, to));
  }

  Future<GameState> showTurn() async {
    for (final step in bloc.state.turn!.steps) {
      await send(StepShown(step));
    }
    return send(const TurnShown());
  }

  Future<GameState> playToEnd() async {
    while (!bloc.state.phase.isOver) {
      await swapAny();
      await showTurn();
    }
    return bloc.state;
  }

  test('ход тратится сразу, а счёт растёт вслед за звеньями', () async {
    final before = bloc.state;
    final swapped = await swapAny();
    expect(swapped.phase, GamePhase.resolving);
    expect(swapped.movesLeft, movesPerGame - 1);
    expect(swapped.score, 0);
    expect(swapped.grid, before.grid);

    for (final step in swapped.turn!.steps) {
      final shown = await send(StepShown(step));
      expect(shown.score, step.score);
      expect(shown.charge, step.charge);
      expect(shown.grid, step.grid);
    }
    final after = await send(const TurnShown());
    expect(after.phase, GamePhase.playing);
    expect(after.score, greaterThan(0));
  });

  test('пока ход проигрывается, новый обмен не принимается', () async {
    final first = await swapAny();
    final second = await swapAny();
    expect(second.turn, same(first.turn));
    expect(second.movesLeft, movesPerGame - 1);
  });

  test('обмен без совпадения не тратит ход', () async {
    final valid = validMoves(bloc.state.grid);
    final (Cell, Cell) useless = [
      for (var row = 0; row < boardSize; row++)
        for (var col = 0; col < boardSize - 1; col++)
          ((row: row, col: col), (row: row, col: col + 1)),
    ].firstWhere((move) => !valid.contains(move));
    final before = bloc.state;

    final swapped = await send(SwapRequested(useless.$1, useless.$2));
    expect(swapped.phase, GamePhase.resolving);
    expect(swapped.turn!.steps, isEmpty);

    final after = await send(const TurnShown());
    expect(after.phase, GamePhase.playing);
    expect(after.movesLeft, movesPerGame);
    expect(after.grid, before.grid);
  });

  test('новая партия сбрасывает счёт, но хранит рекорд и звук', () async {
    await send(const SoundToggled());
    final over = await playToEnd();
    expect(
      over.phase,
      over.score >= goalScore ? GamePhase.won : GamePhase.lost,
    );
    expect(over.best, over.score);
    expect(over.isRecord, isTrue);

    final fresh = await send(const RestartRequested());
    expect(fresh.phase, GamePhase.playing);
    expect(fresh.score, 0);
    expect(fresh.movesLeft, movesPerGame);
    expect(fresh.charge, startCharge);
    expect(fresh.turn, isNull);
    expect(fresh.isRecord, isFalse);
    expect(fresh.best, over.score);
    expect(fresh.muted, isTrue);
  });

  test('рекорд не падает после партии слабее', () async {
    var best = 0;
    for (var game = 0; game < 5; game++) {
      final over = await playToEnd();
      expect(over.isRecord, over.score > best);
      best = max(best, over.score);
      expect(over.best, best);
      await send(const RestartRequested());
    }
  });

  test('перезапуск посреди партии не срабатывает', () async {
    await swapAny();
    final before = bloc.state;
    expect(await send(const RestartRequested()), same(before));
  });
}

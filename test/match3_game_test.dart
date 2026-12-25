import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_match3/art.dart';
import 'package:flame_match3/game_bloc.dart';
import 'package:flame_match3/match3.dart';
import 'package:flame_match3/match3_game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('партию свайпами можно доиграть, фишки стоят по местам', (
    tester,
  ) async {
    // Размер сцены, чтобы координаты экрана совпали с координатами игры.
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(loadArt);
    final sounds = <String>[];
    final bloc = GameBloc(rng: Random(3));
    addTearDown(bloc.close);
    final game = Match3Game(
      bloc: bloc,
      playSound: (file, _) => sounds.add(file),
    );
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    for (final muted in [true, false]) {
      await tester.tapAt(const Offset(340, 660));
      await tester.pump(const Duration(milliseconds: 100));
      expect(bloc.state.muted, muted);
    }

    Offset center(Cell cell) =>
        Offset(18 + (cell.col + 0.5) * 52, 176 + (cell.row + 0.5) * 52);

    while (bloc.state.phase == GamePhase.playing) {
      final movesBefore = bloc.state.movesLeft;
      final (a, b) = validMoves(bloc.state.grid).first;
      await tester.dragFrom(center(a), center(b) - center(a));
      expect(bloc.state.movesLeft, movesBefore - 1);
      for (var frame = 0; bloc.state.phase == GamePhase.resolving; frame++) {
        expect(frame, lessThan(3000), reason: 'анимация зависла');
        await tester.pump(const Duration(milliseconds: 16));
      }
      final views = game.board.descendants().whereType<GemView>().toList();
      expect(views, hasLength(49));
      for (final view in views) {
        final row = view.position.y ~/ 52, col = view.position.x ~/ 52;
        expect(bloc.state.grid[row][col], same(view.gem));
      }
    }

    final won = bloc.state.phase == GamePhase.won;
    expect(sounds, contains('chain_1.wav'));
    expect(sounds.last, won ? 'win.wav' : 'lose.wav');
    expect(bloc.state.best, bloc.state.score);
    // Тряска возвращает поле на место.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(game.board.position.x, closeTo(18, 0.01));

    await tester.tapAt(const Offset(200, 474));
    // Дольше таймера, которым Flutter отличает касание от жеста.
    await tester.pump(const Duration(milliseconds: 100));
    expect(bloc.state.phase, GamePhase.playing);
    expect(bloc.state.movesLeft, movesPerGame);
  });

  testWidgets('подсказка новой партии не наследует масштаб каскада', (
    tester,
  ) async {
    await tester.runAsync(loadArt);
    final bloc = GameBloc(rng: Random(4));
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    final hint = game.world
        .descendants()
        .whereType<TextComponent>()
        .singleWhere((view) => view.text == 'Меняйте соседние фишки свайпом');
    while (!bloc.state.phase.isOver) {
      final (a, b) = validMoves(bloc.state.grid).first;
      bloc.add(SwapRequested(a, b));
      do {
        await tester.pump(const Duration(milliseconds: 16));
      } while (bloc.state.phase == GamePhase.resolving);
    }
    expect(hint.scale.x, greaterThan(1), reason: 'нужен каскад в конце');

    bloc.add(const RestartRequested());
    await tester.pump();
    await tester.pump();
    expect(hint.text, 'Меняйте соседние фишки свайпом');
    expect(hint.scale.x, 1);
  });

  testWidgets('в звене звучат не больше трёх одинаковых бонусов', (
    tester,
  ) async {
    await tester.runAsync(loadArt);
    final sounds = <String>[];
    final bloc = GameBloc(rng: Random(5));
    addTearDown(bloc.close);
    final game = Match3Game(
      bloc: bloc,
      playSound: (file, _) => sounds.add(file),
    );
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    game.announce(
      CascadeStep(
        removed: const [],
        created: const {},
        grid: bloc.state.grid,
        chain: 1,
        score: 0,
        charge: 0,
        shots: [
          (cell: (row: 0, col: 0), bonus: Bonus.color, color: GemColor.red),
          for (var row = 0; row < 5; row++)
            (cell: (row: row, col: 1), bonus: Bonus.row, color: GemColor.blue),
        ],
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(sounds.where((file) => file == 'rocket.wav'), hasLength(3));
    expect(sounds.where((file) => file == 'bomb.wav'), hasLength(1));
  });

  test('обычный ход не получает яркого отклика', () {
    CascadeStep step({required int chain, required int removed}) => CascadeStep(
      removed: List.filled(removed, Gem(GemColor.red)),
      created: const {},
      grid: const [],
      chain: chain,
      score: 0,
      charge: 0,
    );
    expect(intensity(step(chain: 1, removed: 3)), 0);
    expect(intensity(step(chain: 2, removed: 3)), 1);
    expect(intensity(step(chain: 1, removed: 14)), 2);
    expect(intensity(step(chain: 9, removed: 49)), 5);
  });
}

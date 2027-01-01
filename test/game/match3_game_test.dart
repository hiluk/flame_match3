import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_match3/game/board_view.dart';
import 'package:flame_match3/game/end_panel.dart';
import 'package:flame_match3/game/game_bloc.dart';
import 'package:flame_match3/game/hud.dart';
import 'package:flame_match3/game/ice_view.dart';
import 'package:flame_match3/game/match3_game.dart';
import 'package:flame_match3/skins/skin.dart';
import 'package:flame_match3/skins/skin_cubit.dart';
import 'package:flame_match3/skins/skin_picker.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';

void main() {
  testWidgets('партию свайпами можно доиграть, фишки стоят по местам', (
    tester,
  ) async {
    // Размер сцены, чтобы координаты экрана совпали с координатами игры.
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(Skin.soft.load);
    final sounds = <String>[];
    final bloc = GameBloc(GameStorage(), rng: Random(3));
    addTearDown(bloc.close);
    final game = Match3Game(
      bloc: bloc,
      skins: SkinCubit(GameStorage()),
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
    expect(bloc.state.best, bloc.state.result);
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
    await tester.runAsync(Skin.soft.load);
    final bloc = GameBloc(GameStorage(), rng: Random(0));
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc, skins: SkinCubit(GameStorage()));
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
    await tester.runAsync(Skin.soft.load);
    final sounds = <String>[];
    final bloc = GameBloc(GameStorage(), rng: Random(5));
    addTearDown(bloc.close);
    final game = Match3Game(
      bloc: bloc,
      skins: SkinCubit(GameStorage()),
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
          (cell: (row: 0, col: 0), bonus: Bonus.bomb, color: GemColor.red),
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

  testWidgets('смена стиля ждёт конца хода и не меняет партию', (tester) async {
    await tester.runAsync(
      () => Future.wait([Skin.soft.load(), Skin.glass.load()]),
    );
    final bloc = GameBloc(GameStorage(), rng: Random(6));
    addTearDown(bloc.close);
    final skins = SkinCubit(GameStorage());
    addTearDown(skins.close);
    final game = Match3Game(bloc: bloc, skins: skins);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    final (a, b) = validMoves(bloc.state.grid).first;
    bloc.add(SwapRequested(a, b));
    await tester.pump(const Duration(milliseconds: 16));
    skins.select(Skin.glass);
    await tester.pump(const Duration(milliseconds: 16));
    expect(bloc.state.phase, GamePhase.resolving);
    expect(game.shownSkin.value, Skin.soft);
    while (bloc.state.phase == GamePhase.resolving) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final before = bloc.state;
    // Новая сцена монтируется за несколько кадров.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(game.shownSkin.value, Skin.glass);
    expect(bloc.state, same(before));
    final views = game.board.descendants().whereType<GemView>().toList();
    expect(views.map((view) => view.gem).toSet(), {
      for (final row in before.grid) ...row,
    });

    // Ход, сделанный в том же кадре, что и смена стиля, доигрывается.
    skins.select(Skin.soft);
    await tester.pump();
    await tester.pump();
    final (c, d) = validMoves(bloc.state.grid).first;
    bloc.add(SwapRequested(c, d));
    for (var i = 0; i < 3000 && bloc.state.movesLeft == 19; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 3000 && bloc.state.phase == GamePhase.resolving; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(bloc.state.phase, GamePhase.playing);
    expect(game.shownSkin.value, Skin.soft);
  });

  testWidgets('в окне выбора нажимается любой стиль', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => Future.wait([for (final skin in Skin.values) skin.load()]),
    );
    final bloc = GameBloc(GameStorage(), rng: Random(7));
    addTearDown(bloc.close);
    final skins = SkinCubit(GameStorage());
    addTearDown(skins.close);
    final game = Match3Game(bloc: bloc, skins: skins);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    Future<void> tap(double x, double y) async {
      await tester.tapAt(Offset(x, y));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    bool isOpen() => game.world.children.whereType<SkinPicker>().isNotEmpty;

    await tap(60, 666);
    expect(isOpen(), isTrue);
    // Под окном поле, свайп до него не доходит.
    await tester.dragFrom(const Offset(200, 250), const Offset(52, 0));
    expect(bloc.state.turn, isNull);
    // Строки идут по порядку стилей.
    for (final skin in Skin.values.reversed) {
      if (!isOpen()) await tap(60, 666);
      await tap(200, 286 + 80.0 * skin.index);
      expect(isOpen(), isFalse);
      expect(game.shownSkin.value, skin);
    }
  });

  for (final (index, level) in levels.indexed) {
    testWidgets('уровень ${index + 1}: цели совпадают с полем', (tester) async {
      await tester.runAsync(Skin.soft.load);
      final storage = GameStorage();
      for (var passed = 0; passed < index; passed++) {
        storage.saveStars(passed, 1);
      }
      final bloc = GameBloc(storage, rng: Random(1), level: index);
      addTearDown(bloc.close);
      final game = Match3Game(bloc: bloc, skins: SkinCubit(GameStorage()));
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();

      /// Клетки льда, которые видит игрок, и сколько в них слоёв.
      Map<Cell, int> shownIce() => {
        for (final tile in game.board.descendants().whereType<IceTile>())
          (row: tile.position.y ~/ 52, col: tile.position.x ~/ 52): tile.layers,
      };
      List<String> shownGoals() => [
        for (final goal in game.world.descendants().whereType<GoalCounter>())
          goal.children.whereType<TextComponent>().single.text,
      ];
      // У выполненной цели вместо числа галочка.
      String left(int count) => count == 0 ? '' : '$count';

      expect(shownIce(), {
        for (var row = 0; row < level.ice.length; row++)
          for (var col = 0; col < boardSize; col++)
            if (level.ice[row][col] != '.')
              (row: row, col: col): int.parse(level.ice[row][col]),
      });
      expect(shownGoals(), [
        for (final count in level.collect.values) '$count',
        if (level.ice.isNotEmpty) '${shownIce().length}',
      ]);

      final toCollect = {...level.collect};
      while (!bloc.state.phase.isOver) {
        final (a, b) = validMoves(bloc.state.grid).first;
        bloc.add(SwapRequested(a, b));
        await tester.pump(const Duration(milliseconds: 16));
        // В нулевом звене фишки только меняются и остаются на поле.
        for (final step in bloc.state.turn!.steps.where((s) => s.chain > 0)) {
          for (final gem in step.removed) {
            if (toCollect[gem.color] case final count? when count > 0) {
              toCollect[gem.color] = count - 1;
            }
          }
        }
        while (bloc.state.phase == GamePhase.resolving) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(shownIce(), bloc.state.ice);
        expect(shownGoals(), [
          for (final count in toCollect.values) left(count),
          if (level.ice.isNotEmpty) left(shownIce().length),
        ]);
      }
    });
  }

  testWidgets('с последнего уровня можно перейти к партии на рекорд', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(Skin.soft.load);
    final storage = GameStorage();
    for (var level = 0; level < levels.length; level++) {
      storage.saveStars(level, 1);
    }
    final bloc = GameBloc(storage, rng: Random(1), level: levels.length - 1);
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc, skins: SkinCubit(GameStorage()));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    Iterable<T> shown<T>() => game.world.descendants().whereType<T>();
    Set<Cell> ice() => {
      for (final tile in game.board.descendants().whereType<IceTile>())
        (row: tile.position.y ~/ 52, col: tile.position.x ~/ 52),
    };
    expect(ice(), hasLength(49));

    for (var tries = 0; bloc.state.phase != GamePhase.won; tries++) {
      expect(tries, lessThan(60), reason: 'уровень не выигрывается');
      if (bloc.state.phase.isOver) bloc.add(const RestartRequested());
      await tester.pump(const Duration(milliseconds: 16));
      while (!bloc.state.phase.isOver) {
        final (a, b) = validMoves(bloc.state.grid).last;
        bloc.add(SwapRequested(a, b));
        do {
          await tester.pump(const Duration(milliseconds: 50));
        } while (bloc.state.phase == GamePhase.resolving);
        expect(ice(), bloc.state.ice.keys.toSet());
      }
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(200, 450));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(bloc.state.level, isNull);
    expect(shown<EndPanel>(), isEmpty);
    expect(shown<ScoreGoal>(), hasLength(1));
    expect(shown<IceTile>(), isEmpty);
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

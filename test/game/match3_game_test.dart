import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_match3/game/board_view.dart';
import 'package:flame_match3/game/end_panel.dart';
import 'package:flame_match3/game/game_bloc.dart';
import 'package:flame_match3/game/hud.dart';
import 'package:flame_match3/game/ice_view.dart';
import 'package:flame_match3/game/match3_game.dart';
import 'package:flame_match3/game/tutorial.dart';
import 'package:flame_match3/levels/level_picker.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flame_match3/ui/art.dart';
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

    await tester.runAsync(loadArt);
    final sounds = <String>[];
    final bloc = GameBloc(GameStorage(), rng: Random(3));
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
        Offset(25 + (cell.col + 0.5) * 50, 162 + (cell.row + 0.5) * 50);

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
        final row = view.position.y ~/ 50, col = view.position.x ~/ 50;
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
    expect(game.board.position.x, closeTo(25, 0.01));

    // «Ещё раз» в окне итога.
    final again = game.world.descendants().whereType<SheetButton>().first;
    final Vector2(:x, :y) = again.absoluteCenter;
    await tester.tapAt(Offset(x, y));
    // Дольше таймера, которым Flutter отличает касание от жеста.
    await tester.pump(const Duration(milliseconds: 100));
    expect(bloc.state.phase, GamePhase.playing);
    expect(bloc.state.movesLeft, movesPerGame);
  });

  testWidgets('надпись каскада не переходит в новую партию', (tester) async {
    await tester.runAsync(loadArt);
    final bloc = GameBloc(GameStorage(), rng: Random(0));
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    while (!bloc.state.phase.isOver) {
      final (a, b) = validMoves(bloc.state.grid).first;
      bloc.add(SwapRequested(a, b));
      do {
        await tester.pump(const Duration(milliseconds: 16));
      } while (bloc.state.phase == GamePhase.resolving);
    }
    final message = game.world
        .descendants()
        .whereType<TextComponent>()
        .singleWhere((view) => view.text.startsWith('Каскад'));
    expect(message.scale.x, greaterThan(1), reason: 'нужен каскад в конце');

    bloc.add(const RestartRequested());
    await tester.pump();
    await tester.pump();
    expect(message.text, isEmpty);
    expect(message.scale.x, 1);
  });

  testWidgets('в звене звучат не больше трёх одинаковых бонусов', (
    tester,
  ) async {
    await tester.runAsync(loadArt);
    final sounds = <String>[];
    final bloc = GameBloc(GameStorage(), rng: Random(5));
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

  test('подсказка выбирает ход к цели, если он есть', () {
    for (var seed = 0; seed < 100; seed++) {
      final grid = Match3(Random(seed)).grid;
      Iterable<GemColor> removedBy(Cell from, Cell to) => Match3.from(
        grid,
        Random(0),
      ).swap(from, to).first.removed.map((gem) => gem.color);
      final move = findTutorialMove(grid, GemColor.red)!;
      final colors = removedBy(move.from, move.to);
      expect(colors, contains(move.color));
      final canCollect = validMoves(
        grid,
      ).any((move) => removedBy(move.$1, move.$2).contains(GemColor.red));
      expect(colors.contains(GemColor.red), canCollect, reason: 'поле $seed');
    }
  });

  testWidgets('первая партия показывает ход, который сработает', (
    tester,
  ) async {
    await tester.runAsync(loadArt);
    final bloc = GameBloc(GameStorage(), rng: Random(1), level: 0);
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    Iterable<Tutorial> shown() =>
        game.world.descendants().whereType<Tutorial>();

    final TutorialMove(:color, :from, :to, :cells) = shown().single.move;
    expect(cells, hasLength(greaterThanOrEqualTo(4)));
    bloc.add(SwapRequested(from, to));
    await tester.pump();
    final step = bloc.state.turn!.steps.first;
    expect(step.removed.map((gem) => gem.color), contains(color));
    do {
      await tester.pump(const Duration(milliseconds: 16));
    } while (bloc.state.phase == GamePhase.resolving);
    expect(shown(), isEmpty);
  });

  testWidgets('на экране уровней выбирается любой открытый', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadArt);
    final storage = GameStorage()
      ..saveStars(0, 3)
      ..saveStars(1, 1);
    final bloc = GameBloc(storage, rng: Random(7), level: 2);
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    Future<void> tap(double x, double y) async {
      await tester.tapAt(Offset(x, y));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    bool isOpen() => game.world.children.whereType<LevelPicker>().isNotEmpty;

    await tap(60, 650);
    expect(isOpen(), isTrue);
    // Под экраном уровней поле, свайп до него не доходит.
    await tester.dragFrom(const Offset(200, 250), const Offset(52, 0));
    expect(bloc.state.turn, isNull);
    // Закрытый уровень не выбирается, «Играть» начинает открытый.
    await tap(54 + 73, 410);
    await tap(54 + 73 * 3, 410);
    await tap(200, 296);
    expect(isOpen(), isFalse);
    expect(bloc.state.level, 1);
    // Крестик возвращает к той же партии.
    final before = bloc.state;
    await tap(60, 650);
    await tap(364, 38);
    expect(isOpen(), isFalse);
    expect(bloc.state, same(before));
  });

  for (final (index, level) in levels.indexed) {
    testWidgets('уровень ${index + 1}: цели совпадают с полем', (tester) async {
      await tester.runAsync(loadArt);
      final storage = GameStorage();
      for (var passed = 0; passed < index; passed++) {
        storage.saveStars(passed, 1);
      }
      final bloc = GameBloc(storage, rng: Random(1), level: index);
      addTearDown(bloc.close);
      final game = Match3Game(bloc: bloc);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();

      /// Клетки льда, которые видит игрок, и сколько в них слоёв.
      Map<Cell, int> shownIce() => {
        for (final tile in game.board.descendants().whereType<IceTile>())
          (row: tile.position.y ~/ 50, col: tile.position.x ~/ 50): tile.layers,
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
    await tester.runAsync(loadArt);
    final storage = GameStorage();
    for (var level = 0; level < levels.length; level++) {
      storage.saveStars(level, 1);
    }
    final bloc = GameBloc(storage, rng: Random(1), level: levels.length - 1);
    addTearDown(bloc.close);
    final game = Match3Game(bloc: bloc);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    Iterable<T> shown<T>() => game.world.descendants().whereType<T>();
    Set<Cell> ice() => {
      for (final tile in game.board.descendants().whereType<IceTile>())
        (row: tile.position.y ~/ 50, col: tile.position.x ~/ 50),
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
    // Долгий кадр не должен прятать звёзды.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(shown<Star>(), hasLength(5));
    expect(shown<Star>().map((star) => star.scale.x), everyElement(1));
    // «На рекорд» в окне последнего уровня.
    await tester.tapAt(const Offset(200, 458));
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

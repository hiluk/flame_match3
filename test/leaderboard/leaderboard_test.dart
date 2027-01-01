import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flame_match3/game/game_bloc.dart';
import 'package:flame_match3/game/match3_game.dart';
import 'package:flame_match3/game/overlays.dart';
import 'package:flame_match3/leaderboard/leaderboard_api.dart';
import 'package:flame_match3/leaderboard/leaderboard_cubit.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flame_match3/ui/art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:match3_rules/match3_rules.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const Move move = ((row: 0, col: 1), (row: 0, col: 2));

Replay replay(int moves) => (seed: 7, moves: List.filled(moves, move));

http.Response table([String name = 'Анна']) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'top': [
        {'rank': 1, 'name': name, 'score': 4100, 'moves': 12, 'isYou': true},
      ],
    }),
  ),
  200,
);

void main() {
  late GameStorage storage;
  late List<http.Request> requests;
  late FutureOr<http.Response> Function(http.Request) answer;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    storage = GameStorage();
    requests = [];
    answer = (_) => table();
  });

  LeaderboardApi api() => LeaderboardApi(
    Uri.parse('https://example.com/api/scores'),
    client: MockClient((request) async {
      requests.add(request);
      return answer(request);
    }),
  );

  Iterable<http.Request> posts() =>
      requests.where((request) => request.method == 'POST');

  /// Рекорд запоминает блок партии, таблица узнаёт итог после него.
  Future<void> finish(LeaderboardCubit cubit, Replay replay, int score) {
    final result = (replay: replay, score: score);
    storage.offerBest(result);
    return cubit.finishGame(result);
  }

  test('без имени партия ждёт, а уходит лучшая', () async {
    final cubit = LeaderboardCubit(api(), storage);
    await finish(cubit, replay(20), 3000);
    await finish(cubit, replay(15), 4000);
    await finish(cubit, replay(15), 3900);
    await cubit.refresh();
    expect(posts(), isEmpty);

    await cubit.rename('  Анна ');
    final body = jsonDecode(posts().single.body) as Map;
    expect(body['name'], 'Анна');
    expect(body['seed'], 7);
    expect(body['moves'], List.filled(15, [0, 1, 0, 2]));
    expect(body, isNot(contains('score')));
    expect(cubit.state.top.single.name, 'Анна');
  });

  test('после сбоя партия отправляется снова', () async {
    final cubit = LeaderboardCubit(api(), storage);
    await cubit.rename('Анна');
    answer = (_) => throw http.ClientException('нет связи');
    await finish(cubit, replay(20), 3000);
    expect(cubit.state.status, LeaderboardStatus.failed);

    answer = (_) => table();
    await cubit.refresh();
    expect(cubit.state.status, LeaderboardStatus.ready);
    expect(posts(), hasLength(2));
  });

  test('отклонённая партия не отправляется по кругу', () async {
    final cubit = LeaderboardCubit(api(), storage);
    await cubit.rename('Анна');
    answer = (_) => http.Response('{}', 422);
    await finish(cubit, replay(20), 3000);
    await cubit.refresh();
    expect(posts(), hasLength(1));
  });

  test('сервер с другими правилами не стирает рекорд', () async {
    final cubit = LeaderboardCubit(api(), storage);
    await cubit.rename('Анна');
    answer = (_) => http.Response('{}', 409);
    await finish(cubit, replay(20), 3000);
    expect(cubit.state.status, LeaderboardStatus.failed);
    expect(storage.best?.score, 3000);
    answer = (_) => table();
    await cubit.refresh();
    expect(posts(), hasLength(2));
  });

  test('негодное имя не принимается, а ошибка 400 не стирает партию', () async {
    final cubit = LeaderboardCubit(api(), storage);
    await finish(cubit, replay(20), 3000);
    await cubit.rename('🇦🇲' * 9);
    expect(cubit.state.name, isNull);
    expect(requests, isEmpty);

    answer = (_) => http.Response('{}', 400);
    await cubit.rename('Анна');
    expect(cubit.state.status, LeaderboardStatus.failed);
    answer = (_) => table();
    await cubit.refresh();
    expect(posts(), hasLength(2));
  });

  test('опоздавший ответ не затирает новый', () async {
    final slow = Completer<http.Response>();
    final cubit = LeaderboardCubit(api(), storage);
    answer = (_) => slow.future;
    final first = cubit.refresh();
    await pumpEventQueue();
    answer = (_) => table('Новая');
    await cubit.refresh();
    slow.complete(table('Старая'));
    await first;
    expect(cubit.state.top.single.name, 'Новая');
  });

  test('имя и идентификатор переживают перезапуск', () async {
    for (var launch = 0; launch < 2; launch++) {
      final cubit = LeaderboardCubit(api(), await GameStorage.open());
      if (launch == 0) await cubit.rename('Анна');
      expect(cubit.state.name, 'Анна');
      await cubit.refresh();
      await pumpEventQueue();
    }
    final players = requests.map((request) => request.headers['X-Player']);
    expect(players.toSet(), hasLength(1));
    expect(players.first, matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('новое имя уходит с лучшей партией и после перезапуска', () async {
    final game = Match3(Random(5));
    final moves = <Move>[];
    while (game.status == GameStatus.playing) {
      final move = validMoves(game.grid).first;
      game.swap(move.$1, move.$2);
      moves.add(move);
    }
    storage = await GameStorage.open();
    final cubit = LeaderboardCubit(api(), storage);
    await cubit.rename('Анна');
    await finish(cubit, (seed: 5, moves: moves), game.score);
    await cubit.rename('Аня');
    await pumpEventQueue();
    final restored = LeaderboardCubit(api(), await GameStorage.open());
    await restored.rename('Анюта');
    final bodies = [for (final post in posts()) jsonDecode(post.body) as Map];
    expect(bodies.map((body) => body['name']), ['Анна', 'Аня', 'Анюта']);
    expect(
      bodies.map((body) => jsonEncode(body['moves'])).toSet(),
      hasLength(1),
    );
  });

  Future<(GameBloc, LeaderboardCubit)> openGame(
    WidgetTester tester, {
    int? level,
  }) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadArt);
    final bloc = GameBloc(storage, rng: Random(3), level: level);
    addTearDown(bloc.close);
    final cubit = LeaderboardCubit(api(), storage);
    addTearDown(cubit.close);
    bloc.results.listen(cubit.finishGame);
    final game = Match3Game(bloc: bloc, leaderboard: cubit);
    await tester.pumpWidget(
      MaterialApp(
        home: GameWidget(game: game, overlayBuilderMap: leaderboardOverlays),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (bloc, cubit);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('без имени можно играть, а назвать себя позже', (tester) async {
    final (bloc, cubit) = await openGame(tester);
    await tester.tap(find.text('Играть без имени'));
    await settle(tester);
    expect(find.text('Как вас зовут?'), findsNothing);
    expect(cubit.state.name, isNull);

    final (a, b) = validMoves(bloc.state.grid).first;
    Offset center(Cell cell) =>
        Offset(25 + 50 * (cell.col + 0.5), 162 + 50 * (cell.row + 0.5));
    await tester.dragFrom(center(a), center(b) - center(a));
    await settle(tester);
    expect(bloc.state.turn, isNotNull);

    while (!bloc.state.phase.isOver) {
      if (bloc.state.phase == GamePhase.playing) {
        final (a, b) = validMoves(bloc.state.grid).first;
        bloc.add(SwapRequested(a, b));
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    expect(requests, isEmpty);
    await cubit.rename('Анна');
    expect(posts(), hasLength(1));
  });

  testWidgets('на уровне имя не спрашивается, а партия на рекорд спросит', (
    tester,
  ) async {
    final (bloc, _) = await openGame(tester, level: 0);
    expect(find.text('Как вас зовут?'), findsNothing);
    await tester.tapAt(const Offset(80, 650));
    await settle(tester);
    // Второй уровень ещё закрыт.
    await tester.tapAt(const Offset(127, 410));
    await settle(tester);
    expect(bloc.state.level, 0);
    await tester.tapAt(const Offset(200, 610));
    await settle(tester);
    expect(bloc.state.level, isNull);
    expect(find.text('Как вас зовут?'), findsOneWidget);
  });

  testWidgets('имя спрашивается до партии, и результат уходит сам', (
    tester,
  ) async {
    final (bloc, _) = await openGame(tester);

    expect(find.text('Как вас зовут?'), findsOneWidget);
    await tester.tapAt(const Offset(200, 600));
    await tester.tap(find.text('Начать'));
    await tester.dragFrom(const Offset(44, 540), const Offset(52, 0));
    await settle(tester);
    expect(find.text('Как вас зовут?'), findsOneWidget);
    expect(bloc.state.turn, isNull);
    // Флаг — это два знака, девятый в имя не помещается.
    await tester.enterText(find.byType(TextField), '🇦🇲' * 9);
    expect(find.text('🇦🇲' * 8), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Анна');
    await tester.pump();
    await tester.tap(find.text('Начать'));
    await settle(tester);
    expect(find.text('Как вас зовут?'), findsNothing);
    expect(posts(), isEmpty);

    while (!bloc.state.phase.isOver) {
      final (a, b) = validMoves(bloc.state.grid).first;
      bloc.add(SwapRequested(a, b));
      do {
        await tester.pump(const Duration(milliseconds: 16));
      } while (bloc.state.phase == GamePhase.resolving);
    }
    expect(replayScore(bloc.state.replay), bloc.state.score);
    await settle(tester);

    expect(jsonDecode(posts().single.body), containsPair('name', 'Анна'));

    // Ссылка в окне итога. Имя можно сменить в таблице.
    final second = tester
        .widget<GameWidget<Match3Game>>(find.byType(GameWidget<Match3Game>))
        .game!
        .world
        .descendants()
        .whereType<SheetButton>()
        .singleWhere((button) => !button.isPrimary)
        .absoluteCenter;
    await tester.tapAt(Offset(second.x, second.y));
    await settle(tester);
    expect(find.text('Таблица лидеров'), findsOneWidget);
    expect(find.text('12 ходов'), findsOneWidget);
    await tester.tap(find.byTooltip('Сменить имя'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Аня');
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await settle(tester);
    expect(jsonDecode(posts().last.body), containsPair('name', 'Аня'));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Закрыть'));
    await settle(tester);
    expect(find.text('Таблица лидеров'), findsNothing);
    expect(bloc.state.phase.isOver, isTrue);
  });
}

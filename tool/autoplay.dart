// Играет сама и меряет кадры: flutter run --profile -t tool/autoplay.dart
// Каждые четыре хода меняет стиль, через минуту пишет итог в лог.
// Рекорд не хранит и в таблицу лидеров ничего не отправляет.
import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flame_match3/game/game_bloc.dart';
import 'package:flame_match3/game/match3_game.dart';
import 'package:flame_match3/skins/skin.dart';
import 'package:flame_match3/skins/skin_cubit.dart';
import 'package:flame_match3/storage/game_storage.dart';
import 'package:flame_match3/ui/backdrop.dart';
import 'package:flutter/material.dart';
import 'package:match3_rules/match3_rules.dart';

const _seconds = int.fromEnvironment('SECONDS', defaultValue: 60);

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final storage = GameStorage();
  final bloc = GameBloc(storage, rng: Random(1));
  final skins = SkinCubit(storage);
  await Future.wait([for (final skin in Skin.values) skin.load()]);
  final game = Match3Game(bloc: bloc, skins: skins);
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: GameWidget(
        game: game,
        backgroundBuilder: (_) => ValueListenableBuilder(
          valueListenable: game.shownSkin,
          builder: (_, skin, _) => Backdrop(skin),
        ),
      ),
    ),
  );

  // Первые секунды уходят на запуск, в замер они не входят.
  await Future<void>.delayed(const Duration(seconds: 3));
  final frames = <FrameTiming>[];
  binding.addTimingsCallback(frames.addAll);
  final clock = Stopwatch()..start();
  var moves = 0;
  while (clock.elapsed.inSeconds < _seconds) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (bloc.state.phase.isOver) {
      bloc.add(const RestartRequested());
    } else if (bloc.state.phase == GamePhase.playing) {
      if (++moves % 4 == 0) {
        skins.select(Skin.values[(skins.state.index + 1) % Skin.values.length]);
      }
      final (from, to) = _bestMove(bloc.state.grid);
      bloc.add(SwapRequested(from, to));
    }
  }
  _report(frames, clock.elapsed, binding.platformDispatcher.displays.first);
}

/// Ход, который сразу убирает больше фишек: так на экране больше эффектов.
Move _bestMove(List<List<Gem>> grid) {
  int gain(Move move) =>
      Match3.from(grid, Random(0)).swap(move.$1, move.$2).first.removed.length;
  return validMoves(grid).reduce((a, b) => gain(b) > gain(a) ? b : a);
}

void _report(List<FrameTiming> frames, Duration time, Display display) {
  final budget = 1000 / display.refreshRate;
  String stats(Duration Function(FrameTiming) part) {
    final times = [for (final frame in frames) part(frame).inMicroseconds / 1e3]
      ..sort();
    final late = times.where((time) => time > budget).length;
    String at(double share) =>
        times[(times.length * share).floor()].toStringAsFixed(1);
    return 'медиана ${at(0.5)} мс, p95 ${at(0.95)}, p99 ${at(0.99)}, '
        'дольше кадра ${(100 * late / times.length).toStringAsFixed(1)} %';
  }

  debugPrint(
    '[autoplay] ${(frames.length / time.inMilliseconds * 1000).toStringAsFixed(1)} FPS '
    'при ${display.refreshRate.toStringAsFixed(0)} Гц, кадров ${frames.length}',
  );
  debugPrint('[autoplay] сборка: ${stats((frame) => frame.buildDuration)}');
  debugPrint('[autoplay] отрисовка: ${stats((frame) => frame.rasterDuration)}');
}

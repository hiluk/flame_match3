import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/widgets.dart';

import 'art.dart';
import 'game_bloc.dart';
import 'game_logger.dart';
import 'match3_game.dart';

void main() {
  const logger = GameLogger();
  Bloc.observer = logger;
  // С тем же зерном и теми же обменами партии повторяются.
  final seed = Random().nextInt(1 << 31);
  logger.log('Зерно: $seed');
  runApp(
    GameWidget(
      // Игра не должна падать, если браузер не дал воспроизвести звук.
      game: Match3Game(
        bloc: GameBloc(rng: Random(seed)),
        playSound: (file, volume) =>
            FlameAudio.play(file, volume: volume).ignore(),
      ),
      backgroundBuilder: (_) => const Backdrop(),
    ),
  );
}

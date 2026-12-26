import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'art.dart';
import 'game_bloc.dart';
import 'game_logger.dart';
import 'match3_game.dart';
import 'skin_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const logger = GameLogger();
  Bloc.observer = logger;
  // С тем же зерном и теми же обменами партии повторяются.
  final seed = Random().nextInt(1 << 31);
  logger.log('Зерно: $seed');
  final game = Match3Game(
    bloc: GameBloc(rng: Random(seed)),
    skins: SkinCubit(await _openStorage(logger)),
    // Игра не должна падать, если браузер не дал воспроизвести звук.
    playSound: (file, volume) => FlameAudio.play(file, volume: volume).ignore(),
  );
  runApp(
    GameWidget(
      game: game,
      backgroundBuilder: (_) => ValueListenableBuilder(
        valueListenable: game.shownSkin,
        builder: (_, skin, _) => Backdrop(skin),
      ),
    ),
  );
}

/// Без хранилища, например в приватном окне, игра работает, но забывает победы.
Future<SharedPreferencesWithCache?> _openStorage(GameLogger logger) async {
  try {
    return await SkinCubit.openStorage();
  } catch (error) {
    logger.log('Победы не сохранятся: $error');
    return null;
  }
}

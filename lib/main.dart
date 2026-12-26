import 'package:bloc/bloc.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'art.dart';
import 'game_bloc.dart';
import 'game_logger.dart';
import 'leaderboard_api.dart';
import 'leaderboard_cubit.dart';
import 'leaderboard_panel.dart';
import 'match3_game.dart';
import 'skin_cubit.dart';

/// Адрес таблицы лидеров, на сайте может быть относительным.
/// Без него игра собирается без таблицы.
const _leaderboardUrl = String.fromEnvironment('LEADERBOARD_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const logger = GameLogger();
  Bloc.observer = logger;
  final game = Match3Game(
    bloc: GameBloc(),
    skins: SkinCubit(await _open(SkinCubit.openStorage, logger)),
    leaderboard: _leaderboardUrl.isEmpty
        ? null
        : LeaderboardCubit(
            LeaderboardApi(Uri.base.resolve(_leaderboardUrl)),
            await _open(LeaderboardCubit.openStorage, logger),
          ),
    // Игра не должна падать, если браузер не дал воспроизвести звук.
    playSound: (file, volume) => FlameAudio.play(file, volume: volume).ignore(),
  );
  runApp(
    // Полю ввода имени нужны темы, переводы и слой для выделения текста.
    MaterialApp(
      title: 'Flame Match-3',
      debugShowCheckedModeBanner: false,
      home: GameWidget(
        game: game,
        overlayBuilderMap: {
          Match3Game.leaderboardOverlay: (_, Match3Game game) =>
              LeaderboardPanel(
                skin: game.shownSkin.value,
                cubit: game.leaderboard!,
                onClose: () =>
                    game.overlays.remove(Match3Game.leaderboardOverlay),
              ),
        },
        backgroundBuilder: (_) => ValueListenableBuilder(
          valueListenable: game.shownSkin,
          builder: (_, skin, _) => Backdrop(skin),
        ),
      ),
    ),
  );
}

/// Без хранилища, например в приватном окне, игра работает, но забывает победы и имя.
Future<SharedPreferencesWithCache?> _open(
  Future<SharedPreferencesWithCache> Function() openStorage,
  GameLogger logger,
) async {
  try {
    return await openStorage();
  } catch (error) {
    logger.log('Хранилище недоступно: $error');
    return null;
  }
}

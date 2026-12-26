import 'package:bloc/bloc.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/material.dart';

import 'game/game_bloc.dart';
import 'game/game_logger.dart';
import 'game/match3_game.dart';
import 'game/overlays.dart';
import 'leaderboard/leaderboard_api.dart';
import 'leaderboard/leaderboard_cubit.dart';
import 'skins/skin_cubit.dart';
import 'storage/game_storage.dart';
import 'ui/backdrop.dart';

/// Адрес таблицы лидеров, на сайте может быть относительным.
/// Без него игра собирается без таблицы.
const _leaderboardUrl = String.fromEnvironment('LEADERBOARD_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const logger = GameLogger();
  Bloc.observer = logger;
  final storage = await _openStorage(logger);
  final bloc = GameBloc(storage);
  final leaderboard = _leaderboardUrl.isEmpty
      ? null
      : LeaderboardCubit(
          LeaderboardApi(Uri.base.resolve(_leaderboardUrl)),
          storage,
        );
  if (leaderboard != null) bloc.results.listen(leaderboard.finishGame);
  final game = Match3Game(
    bloc: bloc,
    skins: SkinCubit(storage),
    leaderboard: leaderboard,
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
        // Клавиатура нужна только полю имени, игра фокус не забирает.
        autofocus: false,
        overlayBuilderMap: leaderboardOverlays,
        backgroundBuilder: (_) => ValueListenableBuilder(
          valueListenable: game.shownSkin,
          builder: (_, skin, _) => Backdrop(skin),
        ),
      ),
    ),
  );
}

Future<GameStorage> _openStorage(GameLogger logger) async {
  try {
    return await GameStorage.open();
  } catch (error) {
    logger.log('Хранилище недоступно: $error');
    return GameStorage();
  }
}

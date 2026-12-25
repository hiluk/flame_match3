import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/widgets.dart';

import 'game_bloc.dart';
import 'match3_game.dart';

void main() => runApp(
  GameWidget(
    // Игра не должна падать, если браузер не дал воспроизвести звук.
    game: Match3Game(
      bloc: GameBloc(),
      playSound: (file) => FlameAudio.play(file).ignore(),
    ),
  ),
);

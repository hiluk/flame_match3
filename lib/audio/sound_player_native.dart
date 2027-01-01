import 'package:flame_audio/flame_audio.dart';

class SoundPlayer {
  void play(String file, double volume) =>
      FlameAudio.play(file, volume: volume).ignore();
}

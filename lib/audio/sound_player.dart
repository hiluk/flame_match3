/// Проигрывает файлы из assets/audio. В браузере — своим плеером,
/// в приложении — через flame_audio.
library;

export 'sound_player_native.dart'
    if (dart.library.js_interop) 'sound_player_web.dart';

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

/// Все звуки идут через один AudioContext. Safari на iPhone включает каждый
/// контекст только касанием, а flame_audio создаёт новый на каждый звук,
/// уже после касания, поэтому часть звуков пропадала.
class SoundPlayer {
  SoundPlayer() {
    _playInSilentMode();
    // Касание снимает запрет браузера, а после звонка или сворачивания
    // возвращает звук. Какое событие считается касанием, зависит от браузера.
    for (final type in const [
      'pointerdown',
      'pointerup',
      'touchend',
      'click',
      'keydown',
      'visibilitychange',
    ]) {
      web.window.addEventListener(
        type,
        ((web.Event _) => _resume().ignore()).toJS,
        web.AddEventListenerOptions(capture: true, passive: true),
      );
    }
    _loadAll().ignore();
  }

  static const _folder = 'assets/audio/';

  /// Звук, который ждал включения дольше, уже не совпадёт с анимацией.
  static const _maxDelay = Duration(milliseconds: 500);

  final _context = web.AudioContext();
  final _buffers = <String, Future<web.AudioBuffer>>{};

  void play(String file, double volume) => _play(file, volume).ignore();

  Future<void> _play(String file, double volume) async {
    final waited = Stopwatch()..start();
    final buffer = await _load(file);
    await _resume();
    if (waited.elapsed > _maxDelay) return;
    final gain = _context.createGain()..gain.value = volume;
    gain.connect(_context.destination);
    _context.createBufferSource()
      ..buffer = buffer
      ..connect(gain)
      ..start();
  }

  /// Без касания обещание браузера ждёт, пока контекст не включат.
  Future<void> _resume() async {
    if (_context.state != 'running') await _context.resume().toDart;
  }

  /// Файлы загружаются заранее, чтобы первый звук не опоздал.
  Future<void> _loadAll() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final asset in manifest.listAssets()) {
      if (asset.startsWith(_folder)) {
        _load(asset.substring(_folder.length)).ignore();
      }
    }
  }

  Future<web.AudioBuffer> _load(String file) =>
      _buffers[file] ??= _decode(file).onError((Object error, stackTrace) {
        // После обрыва сети следующий звук попробует загрузить файл снова.
        _buffers.remove(file);
        Error.throwWithStackTrace(error, stackTrace);
      });

  Future<web.AudioBuffer> _decode(String file) async {
    final data = await rootBundle.load('$_folder$file');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    // Копия нужна потому, что браузер забирает переданный буфер себе.
    return _context
        .decodeAudioData(Uint8List.fromList(bytes).buffer.toJS)
        .toDart;
  }

  /// Без этого Safari глушит Web Audio, когда на iPhone включён беззвучный
  /// режим. Звук игры выключается её собственной кнопкой.
  static void _playInSilentMode() {
    final session = web.window.navigator.getProperty<JSObject?>(
      'audioSession'.toJS,
    );
    session?.setProperty('type'.toJS, 'playback'.toJS);
  }
}

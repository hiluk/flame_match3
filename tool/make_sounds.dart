// Рисует звуки игры в assets/audio: dart run tool/make_sounds.dart
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _rate = 22050;

/// Звенья каскада поднимаются по пентатонике, поэтому любые соседние ноты
/// звучат согласно.
const _chain = [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5];

void main() {
  for (final (i, note) in _chain.indexed) {
    _write('chain_${i + 1}', [note], step: 0, length: 0.25);
  }
  _write('charge', [392, 523.25, 783.99], step: 0.06, length: 0.35);
  _write('win', [523.25, 659.25, 783.99, 1046.5], step: 0.11, length: 0.45);
  _write('lose', [440, 349.23], step: 0.16, length: 0.4);
}

/// Ноты вступают через [step] секунд, каждая затухает за [length].
void _write(
  String name,
  List<double> notes, {
  required double step,
  required double length,
}) {
  final count = ((step * (notes.length - 1) + length) * _rate).round();
  final data = ByteData(44 + count * 2);
  void tag(int offset, String text) {
    for (final (i, code) in text.codeUnits.indexed) {
      data.setUint8(offset + i, code);
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + count * 2, Endian.little);
  tag(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // моно
  data.setUint32(24, _rate, Endian.little);
  data.setUint32(28, _rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, count * 2, Endian.little);

  for (var i = 0; i < count; i++) {
    var sample = 0.0;
    for (final (n, note) in notes.indexed) {
      final t = i / _rate - n * step;
      if (t < 0 || t > length) continue;
      final attack = min(1.0, t / 0.005);
      final fade = pow(1 - t / length, 2);
      sample +=
          attack *
          fade *
          (sin(2 * pi * note * t) + 0.3 * sin(4 * pi * note * t));
    }
    data.setInt16(
      44 + i * 2,
      (sample * 0.3 * 32767).round().clamp(-32768, 32767),
      Endian.little,
    );
  }
  File('assets/audio/$name.wav')
    ..createSync(recursive: true)
    ..writeAsBytesSync(data.buffer.asUint8List());
}

import 'package:flutter/painting.dart';

import 'theme.dart';

/// Рисунки из кода. Ими пользуются и сцена, и виджеты.

final _shadow = Paint()
  ..color = const Color(0x2E1B2A52)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

Path _polygon(List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

Paint _fill(Color color) => Paint()..color = color;

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Лист бумаги с мягкой тенью. Если [fold] больше нуля, правый верхний угол
/// загнут.
void drawSheet(
  Canvas canvas,
  Size size, {
  Color color = Palette.paper,
  double fold = 0,
  Color foldColor = Palette.fold,
  bool isRaised = true,
}) {
  final Size(:width, :height) = size;
  final sheet = _polygon([
    (0, 0),
    (width - fold, 0),
    (width, fold),
    (width, height),
    (0, height),
  ]);
  if (isRaised) canvas.drawPath(sheet.shift(const Offset(0, 2)), _shadow);
  canvas.drawPath(sheet, _fill(color));
  if (fold == 0) return;
  canvas.drawPath(
    _polygon([(width - fold, 0), (width, fold), (width - fold, fold)]),
    _fill(foldColor),
  );
}

/// Квадрат поля с линиями между клетками, без отступа по краям.
void drawGrid(Canvas canvas, double cell, int count) {
  final line = Paint()..color = Palette.grid;
  for (var i = 1; i < count; i++) {
    canvas
      ..drawLine(Offset(cell * i, 0), Offset(cell * i, cell * count), line)
      ..drawLine(Offset(0, cell * i), Offset(cell * count, cell * i), line);
  }
}

/// Клетка льда. Соседние клетки сливаются в одно пятно.
void drawIce(Canvas canvas, Rect cell, {required int layers}) {
  final isDouble = layers > 1;
  canvas
    ..drawRect(cell, _fill(isDouble ? Palette.doubleIce : Palette.ice))
    ..drawRect(
      cell.deflate(0.5),
      Paint()
        ..color = isDouble ? Palette.doubleIceEdge : Palette.iceEdge
        ..style = PaintingStyle.stroke,
    );
}

/// Значок цели «лёд»: белый лист, а если есть двойной лёд, под ним тёмный.
void drawIceIcon(Canvas canvas, double side, {required bool hasDouble}) =>
    _inUnits(canvas, side, () {
      if (hasDouble) {
        canvas.drawRect(
          const Rect.fromLTWH(20, 4, 72, 72),
          _fill(Palette.doubleIce),
        );
      }
      canvas.save();
      if (hasDouble) {
        canvas.translate(6, 20);
      } else {
        canvas.translate(13, 13);
      }
      drawSheet(
        canvas,
        const Size.square(74),
        color: Palette.ice,
        fold: 21,
        foldColor: const Color(0xFF9DB0E6),
      );
      canvas.restore();
    });

/// Рисует в квадрате 100×100, растянутом до [side].
void _inUnits(Canvas canvas, double side, void Function() draw) {
  canvas
    ..save()
    ..scale(side / 100);
  draw();
  canvas.restore();
}

/// Значок, вписанный в квадрат со стороной [side].
typedef DrawIcon = void Function(Canvas canvas, double side);

void drawLevelsIcon(Canvas canvas, double side) => _inUnits(canvas, side, () {
  for (final x in const [12.0, 54.0]) {
    for (final y in const [12.0, 54.0]) {
      canvas.drawRect(Rect.fromLTWH(x, y, 34, 34), _fill(Palette.ink));
    }
  }
});

void drawLeadersIcon(Canvas canvas, double side) => _inUnits(canvas, side, () {
  for (final (x, top) in const [(8.0, 50.0), (37.0, 14.0), (66.0, 36.0)]) {
    canvas.drawRect(Rect.fromLTRB(x, top, x + 26, 90), _fill(Palette.ink));
  }
});

void drawSoundIcon(Canvas canvas, double side, {required bool isMuted}) =>
    _inUnits(canvas, side, () {
      canvas.drawPath(
        _polygon([(8, 34), (28, 34), (54, 12), (54, 88), (28, 66), (8, 66)]),
        _fill(Palette.ink),
      );
      final line = _stroke(Palette.ink, 8);
      if (isMuted) {
        canvas
          ..drawLine(const Offset(68, 38), const Offset(92, 62), line)
          ..drawLine(const Offset(92, 38), const Offset(68, 62), line);
        return;
      }
      canvas
        ..drawPath(
          Path()
            ..moveTo(68, 32)
            ..quadraticBezierTo(80, 50, 68, 68),
          line,
        )
        ..drawPath(
          Path()
            ..moveTo(80, 20)
            ..quadraticBezierTo(100, 50, 80, 80),
          line,
        );
    });

void drawCloseIcon(Canvas canvas, double side) => _inUnits(canvas, side, () {
  final line = _stroke(Palette.ink, 17)..strokeCap = StrokeCap.butt;
  canvas
    ..drawLine(const Offset(14, 14), const Offset(86, 86), line)
    ..drawLine(const Offset(86, 14), const Offset(14, 86), line);
});

void drawCheckIcon(Canvas canvas, double side) => _inUnits(
  canvas,
  side,
  () => canvas.drawPath(
    Path()
      ..moveTo(14, 54)
      ..lineTo(40, 78)
      ..lineTo(88, 24),
    _stroke(Palette.green, 17),
  ),
);

void drawLockIcon(Canvas canvas, double side) => _inUnits(canvas, side, () {
  const color = Color(0xFF8497D2);
  canvas
    ..drawRect(const Rect.fromLTRB(18, 44, 82, 92), _fill(color))
    ..drawPath(
      Path()
        ..moveTo(32, 48)
        ..lineTo(32, 30)
        ..arcToPoint(const Offset(68, 30), radius: const Radius.circular(18))
        ..lineTo(68, 48),
      _stroke(color, 10),
    );
});

/// Белый уголок на выбранном, но ещё не пройденном уровне.
void drawMarkerIcon(Canvas canvas, double side) => _inUnits(
  canvas,
  side,
  () => canvas.drawPath(
    _polygon([(20, 30), (80, 30), (50, 70)]),
    _fill(Palette.ice),
  ),
);

/// Стрелка вправо.
void drawArrowIcon(Canvas canvas, double side) => _inUnits(canvas, side, () {
  final arrow = _polygon([
    (4, 36),
    (54, 36),
    (54, 14),
    (96, 50),
    (54, 86),
    (54, 64),
    (4, 64),
  ]);
  canvas
    ..drawPath(arrow.shift(const Offset(0, 3)), _shadow)
    ..drawPath(arrow, _fill(Palette.red));
});

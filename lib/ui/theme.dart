import 'package:flame/text.dart';
import 'package:flutter/painting.dart';

/// Цвета игры. Яркими остаются только фигурки, звёзды и главная кнопка.
abstract final class Palette {
  static const background = Color(0xFFE6ECFC);

  /// Текст, значки и выбранный уровень.
  static const ink = Color(0xFF1B2A52);

  /// Лист окна и его загнутый угол.
  static const paper = Color(0xFFFBFAF5), fold = Color(0xFF8FA6E8);

  /// Второстепенные кнопки.
  static const soft = Color(0xFFDCE4FA);

  /// Главная кнопка и последние ходы.
  static const red = Color(0xFFE5432F), redFold = Color(0xFFF9B8AC);
  static const yellow = Color(0xFFF5B81F), green = Color(0xFF2FA266);

  static const board = Color(0xFFCAD6F6), grid = Color(0xFFBECCF2);

  /// Обычный и двойной лёд.
  static const ice = Color(0xFFFFFFFF), iceEdge = Color(0xFFD5E0F5);
  static const doubleIce = Color(0xFF3B4F97), doubleIceEdge = Color(0xFF4A5FA9);

  /// Пустая часть шкал.
  static const track = Color(0xFFA9BAEC), emptySegment = Color(0xFFCBD5F2);
  static const melted = Color(0xFF5FB4E4);

  static const locked = Color(0xFFB7C5F0), lockedInk = Color(0xFF5268AE);

  /// Затемнение под окнами.
  static const veil = Color(0x941B2A52);
}

TextStyle textStyle(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = Palette.ink,
}) => TextStyle(
  fontFamily: 'Geologica',
  fontSize: size,
  fontWeight: weight,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Те же надписи для сцены.
TextPaint textPaint(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = Palette.ink,
}) => TextPaint(
  style: textStyle(size, weight: weight, color: color),
);

/// Надпись поверх фигурок: обводка отделяет её от любого цвета.
TextPaint outlinedTextPaint(double size) => TextPaint(
  style: textStyle(size, weight: FontWeight.w800).copyWith(
    shadows: [
      for (final offset in const [
        Offset(2, 0),
        Offset(-2, 0),
        Offset(0, 2),
        Offset(0, -2),
        Offset(1.4, 1.4),
        Offset(-1.4, 1.4),
        Offset(1.4, -1.4),
        Offset(-1.4, -1.4),
      ])
        Shadow(color: const Color(0xFFFFFFFF), offset: offset),
    ],
  ),
);

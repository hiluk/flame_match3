import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:match3_rules/match3_rules.dart';

const _pictures = [
  'balls',
  'beam',
  'board',
  'bolt',
  'button_normal',
  'button_pressed',
  'chain_x2',
  'chain_x3',
  'charge_fill',
  'charge_track',
  'gems',
  'moves',
  'progress_fill',
  'progress_track',
  'sound_off',
  'sound_on',
  'star_empty',
  'star_full',
  'window',
];

final _loading = <Skin, Future<void>>{};
final _loaded = <Skin>{};

/// Внешний вид игры: картинки из `assets/images/<имя>`, шрифт и цвета.
/// Стили стоят в том порядке, в котором открываются.
enum Skin {
  soft(
    title: 'Мягкое 3D',
    wins: 0,
    font: 'Unbounded',
    scoreSize: 44,
    ink: Color(0xFF2B2350),
    outline: Colors.white,
    veil: Color(0x594A2F9A),
  ),
  glass(
    title: 'Стекло',
    wins: 1,
    font: 'Geologica',
    scoreSize: 50,
    ink: Colors.white,
    outline: Color(0xFF14151F),
    buttonInk: Color(0xFF14151F),
    veil: Color(0xA605060C),
  ),
  flat(
    title: 'Плоская графика',
    wins: 3,
    font: 'Onest',
    scoreSize: 54,
    ink: Color(0xFF15141A),
    outline: Color(0xFFF6F1E7),
    movesInk: Color(0xFFF6F1E7),
    veil: Color(0xB315141A),
    hasFlight: true,
  ),
  paper(
    title: 'Бумага',
    wins: 6,
    font: 'Nunito',
    scoreSize: 50,
    ink: Color(0xFFFFF6E3),
    outline: Color(0xFF2B4A4E),
    movesInk: Color(0xFF2B4A4E),
    windowInk: Color(0xFF2B4A4E),
    buttonInk: Color(0xFFFFF6E3),
    veil: Color(0x990B2A2E),
  );

  const Skin({
    required this.title,
    required this.wins,
    required this.font,
    required this.scoreSize,
    required this.ink,
    required this.outline,
    required this.veil,
    this.buttonInk = Colors.white,
    this.hasFlight = false,
    Color? movesInk,
    Color? windowInk,
  }) : movesInk = movesInk ?? ink,
       windowInk = windowInk ?? ink;

  final String title;

  /// Сколько побед открывают стиль.
  final int wins;
  final String font;
  final double scoreSize;

  /// Цвет надписей на фоне, на карточке ходов, в окнах и на кнопках.
  final Color ink, movesInk, windowInk, buttonInk;

  /// Обводка надписей поверх фишек.
  final Color outline;

  /// Затемнение под окнами.
  final Color veil;

  /// Есть ли на листе отдельные картинки летящих ракет, без плитки.
  final bool hasFlight;

  /// Загружает картинки и шрифт в общий кеш. Остальные методы берут их оттуда.
  Future<void> load() async {
    if (_loaded.contains(this)) return;
    try {
      await (_loading[this] ??= _load());
      _loaded.add(this);
    } finally {
      // После ошибки следующая попытка загрузит заново.
      _loading.remove(this);
    }
  }

  Future<void> _load() async {
    final loader = FontLoader(font);
    for (final weight in ['Regular', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/$font-$weight.ttf'));
    }
    await Future.wait([
      loader.load(),
      Flame.images.loadAll([for (final picture in _pictures) _path(picture)]),
    ]);
  }

  /// Только фишки: их видно в выборе стиля до того, как стиль надет.
  Future<void> loadGems() async {
    if (!_loaded.contains(this)) await Flame.images.load(_path('gems'));
  }

  String _path(String picture) => '$name/$picture.webp';

  Sprite sprite(String picture) =>
      Sprite(Flame.images.fromCache(_path(picture)));

  /// Лист фишек: столбцы по порядку [GemColor], строки — обычная и бонусы.
  Sprite gem(GemColor color, [Bonus? bonus]) => _tile(
    'gems',
    column: color.index,
    row: bonus == null ? 0 : bonus.index + 1,
    side: 192,
  );

  /// Ракета в полёте.
  Sprite flight(GemColor color, Bonus bonus) => hasFlight
      ? _tile('gems', column: color.index, row: bonus.index + 4, side: 192)
      : gem(color, bonus);

  Sprite ball(GemColor color) =>
      _tile('balls', column: color.index, row: 0, side: 48);

  Sprite _tile(
    String picture, {
    required int column,
    required int row,
    required double side,
  }) => Sprite(
    Flame.images.fromCache(_path(picture)),
    srcPosition: Vector2(column * side, row * side),
    srcSize: Vector2.all(side),
  );

  TextPaint text(double size, {Color? color, bool bold = false}) => TextPaint(
    style: TextStyle(
      fontFamily: font,
      fontSize: size,
      color: color ?? ink,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    ),
  );

  /// Надпись поверх фишек: обводка отделяет её от любого цвета.
  TextPaint outlinedText(double size) => TextPaint(
    style: TextStyle(
      fontFamily: font,
      fontSize: size,
      color: ink,
      fontWeight: FontWeight.w700,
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
          Shadow(color: outline, offset: offset),
      ],
    ),
  );
}

/// Слово «победа» в нужной форме: 1 победа, 2 победы, 5 побед.
String winsText(int count) {
  final tens = count % 100, ones = count % 10;
  final word = tens >= 11 && tens <= 14
      ? 'побед'
      : switch (ones) {
          1 => 'победа',
          2 || 3 || 4 => 'победы',
          _ => 'побед',
        };
  return '$count $word';
}

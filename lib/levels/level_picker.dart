import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/art.dart';
import '../ui/drawing.dart';
import '../ui/texts.dart';
import '../ui/theme.dart';

/// Экран уровней: карточка выбранного, плитки всех и партия на рекорд.
class LevelPicker extends PositionComponent {
  LevelPicker({
    required this.stars,
    required int? current,
    required this.onSelect,
    required this.onClose,
  }) : _selected = current ?? min(stars.length, levels.length - 1),
       super(size: Vector2(400, 700), priority: 20);

  /// Звёзды открытых ранее уровней. Следующий за ними тоже открыт.
  final List<int> stars;

  final void Function(int? level) onSelect;
  final VoidCallback onClose;

  /// Уровень, который показан в карточке.
  int _selected;

  static const _columns = 5;

  @override
  void onLoad() => _show();

  void _show() {
    removeAll(children);
    addAll([
      Shield(),
      Label(
        'Уровни',
        Vector2(24, 41),
        size: 31,
        weight: FontWeight.w800,
        anchor: Anchor.centerLeft,
      ),
      IconTap(drawCloseIcon, center: Vector2(364, 38), onPressed: _close),
      LevelCard(_selected, onPlay: () => _play(_selected)),
      for (var level = 0; level < levels.length; level++)
        LevelTile(
          level,
          stars: level < stars.length ? stars[level] : 0,
          isOpen: level <= stars.length,
          isSelected: level == _selected,
          position: Vector2(
            20 + 73.0 * (level % _columns),
            372 + 96.0 * (level ~/ _columns),
          ),
          onPressed: () {
            _selected = level;
            _show();
          },
        ),
      _RecordTile(onPressed: () => _play(null)),
    ]);
  }

  void _close() {
    removeFromParent();
    onClose();
  }

  void _play(int? level) {
    _close();
    onSelect(level);
  }
}

/// Цель, ходы и карта льда одного уровня.
class LevelCard extends Sheet {
  LevelCard(int level, {required VoidCallback onPlay})
    : super(
        position: Vector2(20, 72),
        size: Vector2(360, 280),
        fold: 22,
        children: [
          Label(
            'Уровень ${level + 1}',
            Vector2(28, 45),
            size: 24,
            weight: FontWeight.w800,
            anchor: Anchor.centerLeft,
          ),
          ..._goal(levels[level]),
          Label(
            movesText(levels[level].moves),
            Vector2(28, 157),
            size: 18,
            weight: FontWeight.w600,
            anchor: Anchor.centerLeft,
          ),
          _LevelMap(levels[level]),
          SheetButton(
            'Играть',
            position: Vector2(28, 194),
            width: 304,
            onPressed: onPlay,
          ),
        ],
      );

  static List<Component> _goal(Level rules) {
    final ice = rules.ice.join().replaceAll('.', '');
    final doubles = ice.replaceAll('1', '').length;
    DrawnIcon iceIcon(double side, Vector2 position) => DrawnIcon(
      (canvas, side) => drawIceIcon(canvas, side, hasDouble: doubles > 0),
      side: side,
      position: position,
    );
    if (ice.isNotEmpty && rules.collect.isEmpty) {
      return [
        iceIcon(46, Vector2(49, 103)),
        Label(
          '${ice.length}',
          Vector2(82, doubles > 0 ? 94 : 103),
          size: 28,
          weight: FontWeight.w800,
          anchor: Anchor.centerLeft,
        ),
        if (doubles > 0)
          Label(
            'двойных $doubles',
            Vector2(82, 118),
            size: 14,
            anchor: Anchor.centerLeft,
          ),
      ];
    }
    if (rules.score > 0) {
      return [
        Label(
          '${rules.score}',
          Vector2(28, 94),
          size: 28,
          weight: FontWeight.w800,
          anchor: Anchor.centerLeft,
        ),
        Label('очков', Vector2(28, 118), size: 14, anchor: Anchor.centerLeft),
      ];
    }
    final goals = [
      for (final MapEntry(:key, :value) in rules.collect.entries)
        (Piece(key, side: 38) as PositionComponent, value),
      if (ice.isNotEmpty) (iceIcon(38, Vector2.zero()), ice.length),
    ];
    return [
      for (final (i, (icon, count)) in goals.indexed) ...[
        icon..position = Vector2(47 + 52.0 * i, 86),
        Label(
          '$count',
          Vector2(47 + 52.0 * i, 119),
          size: 18,
          weight: FontWeight.w800,
        ),
      ],
    ];
  }
}

/// Поле уровня в уменьшении: видно, где лежит лёд. Без льда на нём стоят
/// фигурки, которые приносят очки или идут в цель.
class _LevelMap extends PositionComponent {
  _LevelMap(this.rules)
    : super(
        position: Vector2(192, 24),
        size: Vector2.all(142),
        children: [if (rules.ice.isEmpty) ..._pieces(rules)],
      );

  static Iterable<Piece> _pieces(Level rules) {
    final colors = rules.collect.isEmpty
        ? GemColor.values
        : rules.collect.keys.toList();
    final (side, places) = switch (colors.length) {
      1 => (84.0, const [(71.0, 71.0)]),
      2 => (56.0, const [(41.0, 71.0), (101.0, 71.0)]),
      3 => (50.0, const [(43.0, 46.0), (99.0, 46.0), (71.0, 98.0)]),
      _ => (
        38.0,
        const [
          (36.0, 36.0),
          (106.0, 36.0),
          (71.0, 71.0),
          (36.0, 106.0),
          (106.0, 106.0),
        ],
      ),
    };
    return [
      for (final (i, (x, y)) in places.indexed)
        Piece(colors[i], side: side, position: Vector2(x, y)),
    ];
  }

  static const _cell = 18.0, _border = 8.0;

  final Level rules;

  @override
  void render(Canvas canvas) {
    drawSheet(canvas, size.toSize(), color: Palette.board);
    canvas
      ..save()
      ..translate(_border, _border);
    drawGrid(canvas, _cell, boardSize);
    for (final (row, line) in rules.ice.indexed) {
      for (final (col, layers) in line.split('').indexed) {
        if (int.tryParse(layers) case final layers?) {
          drawIce(
            canvas,
            Rect.fromLTWH(col * _cell, row * _cell, _cell, _cell),
            layers: layers,
          );
        }
      }
    }
    canvas.restore();
  }
}

/// Номер уровня и его звёзды. Закрытый уровень бледный и не нажимается.
class LevelTile extends Sheet with TapCallbacks {
  LevelTile(
    int level, {
    required int stars,
    required this.isOpen,
    required bool isSelected,
    required super.position,
    required this.onPressed,
  }) : super(
         size: Vector2(68, 88),
         color: switch ((isOpen, isSelected)) {
           (false, _) => Palette.locked,
           (_, true) => Palette.ink,
           _ => Palette.paper,
         },
         children: [
           Label(
             '${level + 1}',
             Vector2(34, 29),
             size: 30,
             weight: FontWeight.w800,
             color: switch ((isOpen, isSelected)) {
               (false, _) => Palette.lockedInk,
               (_, true) => Palette.ice,
               _ => Palette.ink,
             },
           ),
           if (isOpen && isSelected && stars == 0)
             DrawnIcon(drawMarkerIcon, side: 18, position: Vector2(34, 66))
           else if (isOpen)
             for (var i = 0; i < 3; i++)
               Star(
                 isEarned: i < stars,
                 side: 18,
                 position: Vector2(14 + 20.0 * i, 65),
               )
           else
             DrawnIcon(drawLockIcon, side: 20, position: Vector2(34, 64)),
         ],
       );

  final bool isOpen;
  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) {
    if (isOpen) onPressed();
  }
}

/// Партия на рекорд: её результат идёт в таблицу лидеров.
class _RecordTile extends Sheet with TapCallbacks {
  _RecordTile({required this.onPressed})
    : super(
        position: Vector2(20, 580),
        size: Vector2(360, 62),
        color: Palette.soft,
        children: [
          Label(
            'На рекорд',
            Vector2(22, 31),
            size: 19,
            weight: FontWeight.w700,
            anchor: Anchor.centerLeft,
          ),
          Label(
            '${Level.record.score} очков за ${movesText(Level.record.moves)}',
            Vector2(338, 31),
            anchor: Anchor.centerRight,
          ),
        ],
      );

  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

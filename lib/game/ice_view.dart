import 'dart:ui';

import 'package:flame/components.dart';
import 'package:match3_rules/match3_rules.dart';

import 'board_geometry.dart';

/// Лёд в одной клетке. Нарисован кодом, поэтому одинаков во всех стилях.
class IceTile extends PositionComponent {
  IceTile({required this.layers, this.onTop = false, super.position})
    : super(size: Vector2.all(cellSize));

  int layers;

  /// Лежит ли лёд поверх фишки: тогда он прозрачнее, а рамка толще.
  final bool onTop;

  static const _thin = Color(0xB36EC8F5), _thick = Color(0xE62F8FD8);
  static const _thinOnTop = Color(0x339ADCFF), _thickOnTop = Color(0x662F8FD8);

  @override
  void render(Canvas canvas) {
    final tile = RRect.fromRectAndRadius(
      size.toRect().deflate(2),
      const Radius.circular(9),
    );
    canvas
      ..drawRRect(
        tile,
        Paint()
          ..color = switch (layers) {
            1 => onTop ? _thinOnTop : _thin,
            _ => onTop ? _thickOnTop : _thick,
          },
      )
      ..drawRRect(
        tile.deflate(onTop ? 2 : 1),
        Paint()
          ..color = onTop
              ? (layers > 1 ? _thick : const Color(0xFF9ADCFF))
              : const Color(0xF2FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = onTop ? 5 : 2,
      );
  }
}

/// Лёд поля.
class IceView extends PositionComponent {
  IceView({required this.onTop}) : super(priority: onTop ? 1 : 0);

  final bool onTop;
  final _tiles = <Cell, IceTile>{};

  /// Приводит лёд к [ice]: слои истончаются, растаявшие клетки пропадают.
  void show(Map<Cell, int> ice) {
    for (final cell in [..._tiles.keys]) {
      if (!ice.containsKey(cell)) _tiles.remove(cell)!.removeFromParent();
    }
    for (final MapEntry(key: cell, value: layers) in ice.entries) {
      if (_tiles[cell] case final tile?) {
        tile.layers = layers;
      } else {
        add(
          _tiles[cell] = IceTile(
            layers: layers,
            onTop: onTop,
            position: Vector2(cell.col * cellSize, cell.row * cellSize),
          ),
        );
      }
    }
  }
}

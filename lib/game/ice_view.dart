import 'dart:ui';

import 'package:flame/components.dart';
import 'package:match3_rules/match3_rules.dart';

import 'board_geometry.dart';

/// Лёд в одной клетке, под фишкой. Нарисован кодом, поэтому одинаков во всех стилях.
class IceTile extends PositionComponent {
  IceTile({required this.layers, super.position})
    : super(size: Vector2.all(cellSize));

  int layers;

  static const _thin = Color(0xB36EC8F5), _thick = Color(0xE62F8FD8);

  @override
  void render(Canvas canvas) {
    final tile = RRect.fromRectAndRadius(
      size.toRect().deflate(2),
      const Radius.circular(9),
    );
    canvas
      ..drawRRect(tile, Paint()..color = layers == 1 ? _thin : _thick)
      ..drawRRect(
        tile.deflate(1),
        Paint()
          ..color = const Color(0xF2FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }
}

/// Лёд поля.
class IceView extends PositionComponent {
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
            position: Vector2(cell.col * cellSize, cell.row * cellSize),
          ),
        );
      }
    }
  }
}

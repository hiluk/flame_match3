import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/drawing.dart';
import 'board_geometry.dart';

/// Лёд в одной клетке, под фигуркой.
class IceTile extends PositionComponent {
  IceTile({required this.layers, super.position})
    : super(size: Vector2.all(cellSize));

  int layers;

  @override
  void render(Canvas canvas) => drawIce(canvas, size.toRect(), layers: layers);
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

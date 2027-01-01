import 'package:flame/components.dart';
import 'package:match3_rules/match3_rules.dart';

const cellSize = 50.0;

/// Сторона фигурки без тени.
const pieceSide = 39.0;

const boardSide = cellSize * boardSize;

/// Середина клетки, отсчёт от угла поля.
Vector2 cellCenter(num row, num col) =>
    Vector2((col + 0.5) * cellSize, (row + 0.5) * cellSize);

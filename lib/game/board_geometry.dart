import 'package:flame/components.dart';
import 'package:match3_rules/match3_rules.dart';

const cellSize = 52.0;

/// Плитка фишки на листе шире клетки: в неё входит тень.
const gemTile = 64.0;

const boardSide = cellSize * boardSize;

/// Середина клетки, отсчёт от угла поля.
Vector2 cellCenter(num row, num col) =>
    Vector2((col + 0.5) * cellSize, (row + 0.5) * cellSize);

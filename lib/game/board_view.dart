import 'dart:async';
import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/particles.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:match3_rules/match3_rules.dart';

import '../skins/skin.dart';
import '../ui/art.dart';
import 'board_geometry.dart';
import 'bonus_effects.dart';
import 'ice_view.dart';

/// Сила отклика от 0 до 5. Обычный ход её не получает: яркие эффекты
/// заметны, пока они редкие.
int intensity(CascadeStep step) =>
    step.chain == 0 ? 0 : min(5, step.chain - 1 + step.removed.length ~/ 7);

/// Вспышка накрывает те же клетки 3×3, которые очищает взрыв.
const _blastRadius = 1.9 * cellSize;

/// Поле: фишки, их анимации и свайпы.
class BoardView extends PositionComponent with DragCallbacks {
  BoardView(this.skin, {required this.onSwipe})
    : super(position: Vector2(18, 176), size: Vector2.all(boardSide));

  final Skin skin;
  final void Function(Cell from, Cell to) onSwipe;
  final _gems = <Gem, GemView>{};
  late final _ice = IceView(onTop: skin.fillsCell);

  /// Обрезает фишки, которые ещё падают из-за верхнего края.
  final _clip = ClipComponent.rectangle(size: Vector2.all(boardSide));

  Vector2? _dragStart;
  final _dragDelta = Vector2.zero();

  @override
  Future<void> onLoad() => addAll([
    // На картинке вокруг поля рамка и тень.
    Picture(skin, 'board', position: Vector2.all(-80), size: Vector2.all(524)),
    _ice,
    _clip,
  ]);

  void reset(List<List<Gem>> grid, {Map<Cell, int> ice = const {}}) {
    _ice.show(ice);
    _clip.removeAll(_gems.values);
    _gems.clear();
    for (final (row, line) in grid.indexed) {
      for (final (col, gem) in line.indexed) {
        _spawn(gem, cellCenter(row, col));
      }
    }
  }

  GemView _spawn(Gem gem, Vector2 position) {
    final view = _gems[gem] = GemView(skin, gem, position);
    _clip.add(view);
    return view;
  }

  Future<void> animateSwap(Gem a, Gem b, {required bool returns}) {
    final viewA = _gems[a]!, viewB = _gems[b]!;
    final toA = viewB.position.clone(), toB = viewA.position.clone();
    EffectController controller() => EffectController(
      duration: 0.15,
      reverseDuration: returns ? 0.15 : null,
      curve: Curves.easeInOut,
    );
    return _run([
      (viewA, MoveEffect.to(toA, controller())),
      (viewB, MoveEffect.to(toB, controller())),
    ]);
  }

  Future<void> animateStep(CascadeStep step, {int gained = 0}) async {
    final power = intensity(step);
    final removed = [for (final gem in step.removed) _gems.remove(gem)!];
    for (final MapEntry(key: gem, value: cell) in step.created.entries) {
      _spawn(gem, cellCenter(cell.row, cell.col));
    }
    for (final (:cell, :bonus, :color) in step.shots) {
      final center = cellCenter(cell.row, cell.col);
      unawaited(
        addAll(
          bonus == Bonus.bomb
              ? [Explosion(center, radius: _blastRadius)]
              : lineShot(skin, cell, bonus, color),
        ),
      );
    }
    if (step.blast case final cell?) {
      add(Explosion(cellCenter(cell.row, cell.col), radius: _blastRadius));
    }
    if (gained > 0) _celebrate(removed, gained, power);
    await _run([
      for (final view in removed)
        (
          view,
          ScaleEffect.to(
            Vector2.zero(),
            // Перед сильным ударом поле на миг замирает.
            EffectController(duration: 0.18, startDelay: power >= 2 ? 0.08 : 0),
          ),
        ),
    ]);
    _clip.removeAll(removed);
    _ice.show(step.ice);

    final moves = <(GemView, Effect)>[];
    for (var col = 0; col < boardSize; col++) {
      final column = [for (final row in step.grid) row[col]];
      final fresh = column.where((gem) => !_gems.containsKey(gem)).length;
      for (final (row, gem) in column.indexed) {
        final view = _gems[gem] ?? _spawn(gem, cellCenter(row - fresh, col));
        final target = cellCenter(row, col);
        final cells = view.position.distanceTo(target) / cellSize;
        if (cells < 0.01) continue;
        moves.add((
          view,
          MoveEffect.to(
            target,
            EffectController(
              duration: 0.12 + 0.05 * cells,
              curve: Curves.easeIn,
            ),
          ),
        ));
      }
    }
    await _run(moves);
  }

  /// Очки над убранными фишками, а в каскаде ещё осколки и тряска.
  void _celebrate(List<GemView> removed, int gained, int power) {
    final middle =
        removed.fold(Vector2.zero(), (sum, view) => sum + view.position) /
        removed.length.toDouble();
    add(
      TextComponent(
        text: '+$gained',
        // У края поля надпись не должна уходить за экран.
        position: Vector2(middle.x.clamp(50, boardSide - 50), middle.y),
        anchor: Anchor.center,
        priority: 4,
        textRenderer: skin.outlinedText(18 + 4.0 * power),
        children: [
          MoveEffect.by(Vector2(0, -40), EffectController(duration: 0.7)),
          RemoveEffect(delay: 0.7),
        ],
      ),
    );
    if (power == 0) return;
    for (final view in removed) {
      final ball = skin.ball(view.gem.color);
      add(
        ParticleSystemComponent(
          position: view.position.clone(),
          priority: 1,
          particle: Particle.generate(
            count: 2 + power,
            lifespan: 0.5,
            generator: (_) => AcceleratedParticle(
              speed:
                  (Vector2.random() - Vector2.all(0.5)) * (160.0 + 60 * power),
              acceleration: Vector2(0, 300),
              child: ComputedParticle(
                renderer: (canvas, particle) => ball.render(
                  canvas,
                  size: Vector2.all(12 * (1 - particle.progress)),
                  anchor: Anchor.center,
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (power < 2) return;
    // Зигзаг заканчивается в исходной точке, поле не сдвигается.
    add(
      MoveEffect.by(
        Vector2(1.5 * power, 0),
        RepeatedEffectController(ZigzagEffectController(period: 0.08), 3),
      ),
    );
  }

  Future<void> _run(List<(GemView, Effect)> animations) => Future.wait([
    for (final (view, effect) in animations)
      () {
        view.add(effect);
        return effect.completed;
      }(),
  ]);

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _dragStart = event.localPosition.clone();
    _dragDelta.setZero();
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    final start = _dragStart;
    if (start == null) return;
    _dragDelta.add(event.localDelta);
    final (dx, dy) = (_dragDelta.x, _dragDelta.y);
    if (max(dx.abs(), dy.abs()) < cellSize * 0.4) return;
    _dragStart = null;
    final from = (row: start.y ~/ cellSize, col: start.x ~/ cellSize);
    final to = dx.abs() > dy.abs()
        ? (row: from.row, col: from.col + dx.sign.toInt())
        : (row: from.row + dy.sign.toInt(), col: from.col);
    if (_contains(from) && _contains(to)) onSwipe(from, to);
  }

  bool _contains(Cell cell) =>
      cell.row >= 0 &&
      cell.row < boardSize &&
      cell.col >= 0 &&
      cell.col < boardSize;
}

class GemView extends SpriteComponent {
  GemView(Skin skin, this.gem, Vector2 position)
    : super(
        sprite: skin.gem(gem.color, gem.bonus),
        position: position,
        size: Vector2.all(gemTile),
        anchor: Anchor.center,
        paint: smoothPaint(),
      );

  final Gem gem;
  double _time = 0;

  @override
  void update(double dt) => _time += dt;

  /// Ракеты покачиваются в ту сторону, куда полетят.
  @override
  void render(Canvas canvas) {
    final shift = 2 * sin(_time * 3);
    switch (gem.bonus) {
      case Bonus.row:
        canvas.translate(shift, 0);
      case Bonus.column:
        canvas.translate(0, shift);
      case Bonus.bomb || null:
    }
    super.render(canvas);
  }
}

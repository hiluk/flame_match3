import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;

import 'game_bloc.dart';
import 'match3.dart';

const _cell = 52.0;
const _board = _cell * boardSize;

/// Заглушка вместо графики: цвет и число углов.
const _looks = {
  GemColor.red: (color: Color(0xFFE05263), sides: 3, turn: 0.0),
  GemColor.yellow: (color: Color(0xFFE8C547), sides: 4, turn: 0.0),
  GemColor.green: (color: Color(0xFF58A978), sides: 24, turn: 0.0),
  GemColor.blue: (color: Color(0xFF4C8FD6), sides: 4, turn: pi / 4),
  GemColor.purple: (color: Color(0xFF9B5DE5), sides: 6, turn: 0.0),
};

TextPaint _text(double size, [Color color = Colors.white]) => TextPaint(
  style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w600),
);

Vector2 _center(num row, num col) =>
    Vector2((col + 0.5) * _cell, (row + 0.5) * _cell);

/// Сила отклика от 0 до 5. Обычный ход её не получает: яркие эффекты
/// заметны, пока они редкие.
int intensity(CascadeStep step) =>
    step.chain == 0 ? 0 : min(5, step.chain - 1 + step.removed.length ~/ 7);

/// Сцена: показывает состояние [GameBloc] и сообщает ему о действиях игрока.
class Match3Game extends FlameGame {
  Match3Game({required this.bloc, this.playSound})
    : super(
        camera: CameraComponent.withFixedResolution(width: 400, height: 700),
      );

  final GameBloc bloc;

  /// Проигрывает файл из assets/audio. Без него игра беззвучна.
  final void Function(String file)? playSound;

  late final board = BoardView(
    onSwipe: (from, to) => bloc.add(SwapRequested(from, to)),
  );
  final _message = TextComponent(
    position: Vector2(200, 570),
    anchor: Anchor.center,
    textRenderer: _text(22, const Color(0xFFE8C547)),
  );

  @override
  Color backgroundColor() => const Color(0xFF1B1F2A);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    await world.add(
      FlameBlocProvider<GameBloc, GameState>.value(
        value: bloc,
        children: [
          board,
          HudText(
            position: Vector2(200, 60),
            textRenderer: _text(26),
            label: (state) => 'Очки: ${state.score} / $goalScore',
          ),
          HudText(
            position: Vector2(200, 95),
            textRenderer: _text(18, const Color(0xFFAAB3C5)),
            label: (state) => 'Ходов: ${state.movesLeft}',
          ),
          _message,
          ChargeBar(),
          SoundButton(),
          FlameBlocListener<GameBloc, GameState>(
            listenWhen: (previous, state) => previous.phase != state.phase,
            onNewState: (state) => switch (state.phase) {
              GamePhase.resolving => _playTurn(state.turn!),
              GamePhase.won || GamePhase.lost => _finish(state),
              GamePhase.playing => null,
            },
          ),
          FlameBlocListener<GameBloc, GameState>(
            listenWhen: (previous, state) =>
                previous.phase.isOver && !state.phase.isOver,
            onInitialState: _start,
            onNewState: _start,
          ),
        ],
      ),
    );
  }

  void _start(GameState state) {
    board.reset(state.grid);
    _say('Меняйте соседние фишки свайпом');
  }

  Future<void> _playTurn(Turn turn) async {
    final (:first, :second, :steps) = turn;
    var score = bloc.state.score;
    _say('');
    await board.animateSwap(first, second, returns: steps.isEmpty);
    for (final step in steps) {
      bloc.add(StepShown(step));
      _announce(step);
      await board.animateStep(step, gained: step.score - score);
      score = step.score;
    }
    bloc.add(const TurnShown());
  }

  /// Масштаб задаётся вместе с текстом, чтобы не достался следующей надписи.
  void _say(String text, {double scale = 1}) {
    _message
      ..text = text
      ..scale = Vector2.all(scale);
  }

  void _announce(CascadeStep step) {
    final text = switch (step) {
      CascadeStep(effect: ChargeEffect.blast) => 'Заряд: взрыв!',
      CascadeStep(effect: ChargeEffect.color) => 'Заряд: один цвет!',
      CascadeStep(effect: ChargeEffect.bonuses) => 'Заряд: три бонуса!',
      CascadeStep(chain: 0) => 'Ходов нет, перемешиваем',
      CascadeStep(chain: 1) => '',
      CascadeStep(:final chain, :final multiplier) when chain > multiplier =>
        'Каскад $chain: очки ×$multiplier',
      CascadeStep(:final multiplier) => 'Каскад ×$multiplier',
    };
    _say(text, scale: 1 + 0.12 * intensity(step));
    if (step.effect != null) {
      _play('charge');
    } else if (step.chain > 0) {
      _play('chain_${min(step.chain, 6)}');
    }
  }

  void _finish(GameState state) {
    _play(state.phase == GamePhase.won ? 'win' : 'lose');
    world.add(
      EndPanel(state, onRestart: () => bloc.add(const RestartRequested())),
    );
  }

  void _play(String name) {
    if (!bloc.state.muted) playSound?.call('$name.wav');
  }
}

/// Надпись, которая следит за состоянием партии.
class HudText extends TextComponent
    with FlameBlocListenable<GameBloc, GameState> {
  HudText({
    required this.label,
    required super.position,
    required super.textRenderer,
  }) : super(anchor: Anchor.center);

  final String Function(GameState state) label;

  @override
  void onInitialState(GameState state) => text = label(state);

  @override
  void onNewState(GameState state) => text = label(state);
}

class BoardView extends PositionComponent with DragCallbacks {
  BoardView({required this.onSwipe})
    : super(position: Vector2(18, 140), size: Vector2.all(_board));

  final void Function(Cell from, Cell to) onSwipe;
  final _gems = <Gem, GemView>{};

  /// Обрезает фишки, которые ещё падают из-за верхнего края.
  final _clip = ClipComponent.rectangle(size: Vector2.all(_board));

  Vector2? _dragStart;
  final _dragDelta = Vector2.zero();

  @override
  Future<void> onLoad() async => add(_clip);

  void reset(List<List<Gem>> grid) {
    _clip.removeAll(_gems.values);
    _gems.clear();
    for (final (row, line) in grid.indexed) {
      for (final (col, gem) in line.indexed) {
        _spawn(gem, _center(row, col));
      }
    }
  }

  GemView _spawn(Gem gem, Vector2 position) {
    final view = _gems[gem] = GemView(gem, position);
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
      _spawn(gem, _center(cell.row, cell.col));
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

    final moves = <(GemView, Effect)>[];
    for (var col = 0; col < boardSize; col++) {
      final column = [for (final row in step.grid) row[col]];
      final fresh = column.where((gem) => !_gems.containsKey(gem)).length;
      for (final (row, gem) in column.indexed) {
        final view = _gems[gem] ?? _spawn(gem, _center(row - fresh, col));
        final target = _center(row, col);
        final cells = view.position.distanceTo(target) / _cell;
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
        position: Vector2(middle.x.clamp(50, _board - 50), middle.y),
        anchor: Anchor.center,
        priority: 2,
        textRenderer: _text(20 + 5.0 * power),
        children: [
          MoveEffect.by(Vector2(0, -40), EffectController(duration: 0.7)),
          RemoveEffect(delay: 0.7),
        ],
      ),
    );
    if (power == 0) return;
    for (final view in removed) {
      final paint = Paint()..color = _looks[view.gem.color]!.color;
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
                renderer: (canvas, particle) => canvas.drawCircle(
                  Offset.zero,
                  4 * (1 - particle.progress),
                  paint,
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
    if (max(dx.abs(), dy.abs()) < _cell * 0.4) return;
    _dragStart = null;
    final from = (row: start.y ~/ _cell, col: start.x ~/ _cell);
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

  @override
  void render(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), const Radius.circular(8)),
      Paint()..color = const Color(0xFF2A3040),
    );
  }
}

class GemView extends PositionComponent {
  GemView(this.gem, Vector2 position)
    : super(
        position: position,
        size: Vector2.all(_cell),
        anchor: Anchor.center,
      );

  final Gem gem;
  late final _paint = Paint()..color = _looks[gem.color]!.color;
  late final _shape = _polygon();
  static final _stripe = Paint()
    ..color = Colors.white
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;
  static final _ring = Paint()
    ..color = Colors.white
    ..strokeWidth = 5
    ..style = PaintingStyle.stroke;

  Path _polygon() {
    final look = _looks[gem.color]!;
    return Path()..addPolygon([
      for (var i = 0; i < look.sides; i++)
        Offset(_cell / 2, _cell / 2) +
            Offset.fromDirection(
              2 * pi * i / look.sides - pi / 2 + look.turn,
              _cell * 0.42,
            ),
    ], true);
  }

  @override
  void render(Canvas canvas) {
    canvas.drawPath(_shape, _paint);
    const middle = _cell / 2, start = _cell * 0.3, end = _cell * 0.7;
    switch (gem.bonus) {
      case Bonus.row:
        canvas.drawLine(
          const Offset(start, middle),
          const Offset(end, middle),
          _stripe,
        );
      case Bonus.column:
        canvas.drawLine(
          const Offset(middle, start),
          const Offset(middle, end),
          _stripe,
        );
      case Bonus.color:
        canvas.drawCircle(const Offset(middle, middle), _cell * 0.16, _ring);
      case null:
    }
  }
}

/// Шкала под полем: полная запускает случайный эффект.
class ChargeBar extends PositionComponent
    with FlameBlocReader<GameBloc, GameState> {
  ChargeBar() : super(position: Vector2(18, 520), size: Vector2(_board, 14));

  @override
  void render(Canvas canvas) {
    const radius = Radius.circular(7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), radius),
      Paint()..color = const Color(0xFF2A3040),
    );
    final filled = width * min(1, bloc.state.charge / chargeGoal);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, filled, height), radius),
      Paint()..color = const Color(0xFFE8C547),
    );
  }
}

class SoundButton extends PositionComponent
    with TapCallbacks, FlameBlocReader<GameBloc, GameState> {
  SoundButton() : super(position: Vector2(250, 640), size: Vector2(132, 44));

  @override
  void onTapDown(TapDownEvent event) => bloc.add(const SoundToggled());

  @override
  void render(Canvas canvas) => _text(16, const Color(0xFFAAB3C5)).render(
    canvas,
    bloc.state.muted ? 'Звук: выкл' : 'Звук: вкл',
    Vector2(width, height / 2),
    anchor: Anchor.centerRight,
  );
}

class EndPanel extends PositionComponent with TapCallbacks {
  EndPanel(this.state, {required this.onRestart})
    : super(size: Vector2(400, 700), priority: 10);

  final GameState state;
  final VoidCallback onRestart;

  @override
  void onTapDown(TapDownEvent event) {
    removeFromParent();
    onRestart();
  }

  @override
  void render(Canvas canvas) {
    final GameState(:phase, :score, :best, :isRecord) = state;
    final won = phase == GamePhase.won;
    canvas.drawRect(size.toRect(), Paint()..color = const Color(0xD91B1F2A));
    void line(String text, double y, double size, [Color? color]) => _text(
      size,
      color ?? Colors.white,
    ).render(canvas, text, Vector2(200, y), anchor: Anchor.center);
    // Счёт кратен pointsPerGem, поэтому слово всегда «очков».
    line(won ? 'Победа!' : 'Ходы закончились', 270, 36);
    line(
      won ? 'Набрано $score очков' : 'Не хватило ${goalScore - score} очков',
      320,
      24,
    );
    line(
      isRecord ? 'Новый рекорд: $best' : 'Лучший результат: $best',
      356,
      18,
      const Color(0xFFAAB3C5),
    );
    line('Нажмите, чтобы сыграть ещё', 410, 20, const Color(0xFFE8C547));
  }
}

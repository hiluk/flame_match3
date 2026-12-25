import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;

import 'art.dart';
import 'bonus_effects.dart';
import 'game_bloc.dart';
import 'match3.dart';

const _cell = cellSize;
const _board = _cell * boardSize;

Vector2 _center(num row, num col) =>
    Vector2((col + 0.5) * _cell, (row + 0.5) * _cell);

/// Сила отклика от 0 до 5. Обычный ход её не получает: яркие эффекты
/// заметны, пока они редкие.
int intensity(CascadeStep step) =>
    step.chain == 0 ? 0 : min(5, step.chain - 1 + step.removed.length ~/ 7);

/// Не обрезает сцену по краям: тени и затемнение уходят за пределы 400×700.
class _OpenViewport extends FixedResolutionViewport {
  _OpenViewport() : super(resolution: Vector2(400, 700));

  @override
  void clip(Canvas canvas) {}
}

/// Сцена: показывает состояние [GameBloc] и сообщает ему о действиях игрока.
class Match3Game extends FlameGame {
  Match3Game({required this.bloc, this.playSound})
    : super(camera: CameraComponent(viewport: _OpenViewport()));

  final GameBloc bloc;

  /// Проигрывает файл из assets/audio. Без него игра беззвучна.
  final void Function(String file, double volume)? playSound;

  late final board = BoardView(
    onSwipe: (from, to) => bloc.add(SwapRequested(from, to)),
  );
  final _message = TextComponent(
    position: Vector2(200, 612),
    anchor: Anchor.center,
    textRenderer: inkText(13),
  );

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  Future<void> onLoad() async {
    await loadArt();
    camera.viewfinder.anchor = Anchor.topLeft;
    await world.add(
      FlameBlocProvider<GameBloc, GameState>.value(
        value: bloc,
        children: [
          Label('Очки', Vector2(24, 47), anchor: Anchor.centerLeft),
          HudText(
            position: Vector2(22, 84),
            anchor: Anchor.centerLeft,
            textRenderer: inkText(44, bold: true),
            label: (state) => '${state.score}',
          ),
          Picture(
            'progress_track',
            position: Vector2(24, 124),
            size: Vector2(236, 14),
          ),
          FillBar(
            'progress_fill',
            position: Vector2(27, 127),
            size: Vector2(230, 8),
            value: (state) => state.score / goalScore,
          ),
          Label('$goalScore', Vector2(260, 151), anchor: Anchor.centerRight),
          Picture('moves', position: Vector2(242, 2), size: Vector2.all(176)),
          HudText(
            position: Vector2(330, 78),
            anchor: Anchor.center,
            textRenderer: inkText(36, bold: true),
            label: (state) => '${state.movesLeft}',
          ),
          Label('Ходы', Vector2(330, 110)),
          Picture(
            'charge_track',
            position: Vector2(46, 566),
            size: Vector2(330, 18),
          ),
          FillBar(
            'charge_fill',
            position: Vector2(49, 569),
            size: Vector2(324, 12),
            value: (state) => state.charge / chargeGoal,
          ),
          Picture('bolt', position: Vector2(12, 552), size: Vector2.all(46)),
          // Поверх шкал: ракеты вылетают за край поля.
          board,
          _message,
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
      announce(step);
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

  /// Надпись, множитель и звуки звена.
  void announce(CascadeStep step) {
    final text = switch (step) {
      CascadeStep(effect: ChargeEffect.blast) => 'Заряд: взрыв!',
      CascadeStep(effect: ChargeEffect.color) => 'Заряд: один цвет!',
      CascadeStep(effect: ChargeEffect.bonuses) => 'Заряд: три бонуса!',
      CascadeStep(chain: 0) => 'Ходов нет, перемешиваем',
      CascadeStep(chain: 1) => '',
      CascadeStep(:final chain) => 'Каскад $chain',
    };
    _say(text, scale: 1 + 0.12 * intensity(step));
    if (step.multiplier > 1) world.add(MultiplierBadge(step.multiplier));
    if (step.effect != null) {
      _play('charge');
    } else if (step.chain > 0) {
      _play('chain_${min(step.chain, 6)}');
    }
    final bombs = step.shots.where((shot) => shot.bonus == Bonus.color).length;
    _playShots('rocket', step.shots.length - bombs, volume: 0.8);
    _playShots('bomb', bombs + (step.blast == null ? 0 : 1), volume: 1);
  }

  /// В одном звене может сработать десяток бонусов: звучат не больше трёх,
  /// со сдвигом и каждый следующий тише.
  void _playShots(String name, int count, {required double volume}) {
    for (var i = 0; i < min(count, 3); i++) {
      void play() => _play(name, volume: volume / (i + 1));
      if (i == 0) {
        play();
      } else {
        world.add(
          TimerComponent(period: 0.07 * i, removeOnFinish: true, onTick: play),
        );
      }
    }
  }

  void _finish(GameState state) {
    _play(state.phase == GamePhase.won ? 'win' : 'lose');
    world.add(
      EndPanel(state, onRestart: () => bloc.add(const RestartRequested())),
    );
  }

  /// Ноты тише бонусов: удар бомбы должен быть слышен поверх них.
  void _play(String name, {double volume = 0.75}) {
    if (!bloc.state.muted) playSound?.call('$name.wav', volume);
  }
}

/// Надпись, которая следит за состоянием партии.
class HudText extends TextComponent
    with FlameBlocListenable<GameBloc, GameState> {
  HudText({
    required this.label,
    required super.position,
    required super.textRenderer,
    required super.anchor,
  });

  final String Function(GameState state) label;

  @override
  void onInitialState(GameState state) => text = label(state);

  @override
  void onNewState(GameState state) => text = label(state);
}

class BoardView extends PositionComponent with DragCallbacks {
  BoardView({required this.onSwipe})
    : super(position: Vector2(18, 176), size: Vector2.all(_board));

  final void Function(Cell from, Cell to) onSwipe;
  final _gems = <Gem, GemView>{};

  /// Обрезает фишки, которые ещё падают из-за верхнего края.
  final _clip = ClipComponent.rectangle(size: Vector2.all(_board));

  Vector2? _dragStart;
  final _dragDelta = Vector2.zero();

  @override
  Future<void> onLoad() => addAll([
    // На картинке вокруг поля рамка и тень.
    Picture('board', position: Vector2.all(-80), size: Vector2.all(524)),
    _clip,
  ]);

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
    for (final (:cell, :bonus, :color) in step.shots) {
      final center = _center(cell.row, cell.col);
      addAll(
        bonus == Bonus.color
            ? [Explosion(center, radius: 2.6 * _cell)]
            : lineShot(cell, bonus, color),
      );
    }
    if (step.blast case final cell?) {
      add(Explosion(_center(cell.row, cell.col), radius: 1.9 * _cell));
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
        priority: 4,
        textRenderer: outlinedText(18 + 4.0 * power),
        children: [
          MoveEffect.by(Vector2(0, -40), EffectController(duration: 0.7)),
          RemoveEffect(delay: 0.7),
        ],
      ),
    );
    if (power == 0) return;
    for (final view in removed) {
      final ball = ballSprite(view.gem.color);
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
}

class GemView extends SpriteComponent {
  GemView(this.gem, Vector2 position)
    : super(
        sprite: gemSprite(gem.color, gem.bonus),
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
      case Bonus.color || null:
    }
    super.render(canvas);
  }
}

/// Полоса, которая плавно догоняет состояние партии.
class FillBar extends PositionComponent
    with FlameBlocReader<GameBloc, GameState> {
  FillBar(
    String name, {
    required super.position,
    required super.size,
    required this.value,
  }) : _sprite = artSprite(name);

  final double Function(GameState state) value;
  final Sprite _sprite;
  double _shown = 0;

  @override
  void update(double dt) {
    final target = min(1.0, value(bloc.state));
    _shown += (target - _shown) * min(1, dt * 10);
  }

  @override
  void render(Canvas canvas) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width * _shown, height),
        Radius.circular(height / 2),
      ),
    );
    _sprite.render(canvas, size: size);
  }
}

class SoundButton extends PositionComponent
    with TapCallbacks, FlameBlocReader<GameBloc, GameState> {
  SoundButton() : super(position: Vector2(334, 642), size: Vector2.all(48));

  final _on = artSprite('sound_on'), _off = artSprite('sound_off');

  @override
  void onTapDown(TapDownEvent event) => bloc.add(const SoundToggled());

  @override
  void render(Canvas canvas) => (bloc.state.muted ? _off : _on).render(
    canvas,
    // Поля картинки заняты тенью.
    position: Vector2.all(-16),
    size: Vector2.all(80),
    overridePaint: smoothPaint(),
  );
}

/// Множитель звена, появляется под полем.
class MultiplierBadge extends Picture {
  MultiplierBadge(int multiplier)
    : super(
        'chain_x$multiplier',
        position: Vector2(200, 658),
        size: Vector2(150, 90),
        anchor: Anchor.center,
      ) {
    scale = Vector2.zero();
    addAll([
      popIn(),
      ScaleEffect.to(
        Vector2.zero(),
        EffectController(duration: 0.15, startDelay: 0.75),
      ),
      RemoveEffect(delay: 0.9),
    ]);
  }
}

class EndPanel extends PositionComponent {
  EndPanel(this.state, {required this.onRestart})
    : super(size: Vector2(400, 700), priority: 10);

  final GameState state;
  final VoidCallback onRestart;

  @override
  Future<void> onLoad() {
    final GameState(:phase, :score, :best, :isRecord) = state;
    final won = phase == GamePhase.won;
    return addAll([
      RectangleComponent(
        // С запасом на широкие и высокие экраны.
        position: Vector2.all(-3000),
        size: Vector2.all(7000),
        paint: Paint()..color = const Color(0x594A2F9A),
      ),
      Picture('window', position: Vector2(-52, 98), size: Vector2(504, 514)),
      for (final (i, (x, y, size)) in const [
        (98.0, 266.0, 80.0),
        (200.0, 240.0, 112.0),
        (302.0, 266.0, 80.0),
      ].indexed)
        Picture(
            won ? 'star_full' : 'star_empty',
            position: Vector2(x, y),
            size: Vector2.all(size),
            anchor: Anchor.center,
          )
          ..scale = Vector2.zero()
          ..add(popIn(delay: 0.12 * i)),
      Label(
        won ? 'Победа!' : 'Ходы закончились',
        Vector2(200, 342),
        fontSize: won ? 26 : 19,
        bold: true,
      ),
      // Счёт кратен pointsPerGem, поэтому слово всегда «очков».
      Label(
        won ? 'Набрано $score очков' : 'Не хватило ${goalScore - score} очков',
        Vector2(200, 380),
        fontSize: 15,
      ),
      Label(
        isRecord ? 'Новый рекорд: $best' : 'Лучший результат: $best',
        Vector2(200, 408),
      ),
      RestartButton(() {
        removeFromParent();
        onRestart();
      }),
    ]);
  }
}

class RestartButton extends PositionComponent with TapCallbacks {
  RestartButton(this.onPressed)
    : super(position: Vector2(90, 444), size: Vector2(220, 60));

  final VoidCallback onPressed;
  final _normal = artSprite('button_normal');
  final _pressed = artSprite('button_pressed');
  bool _down = false;

  @override
  Future<void> onLoad() async => add(
    Label('Ещё раз', size / 2, fontSize: 16, color: Colors.white, bold: true),
  );

  @override
  void onTapDown(TapDownEvent event) => _down = true;

  @override
  void onTapCancel(TapCancelEvent event) => _down = false;

  @override
  void onTapUp(TapUpEvent event) => onPressed();

  @override
  void render(Canvas canvas) => (_down ? _pressed : _normal).render(
    canvas,
    // Поля картинки заняты тенью.
    position: Vector2.all(-28),
    size: Vector2(276, 116),
    overridePaint: smoothPaint(),
  );
}

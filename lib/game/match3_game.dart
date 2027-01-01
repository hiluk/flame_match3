import 'dart:async';
import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:match3_rules/levels.dart';
import 'package:match3_rules/match3_rules.dart';

import '../leaderboard/leaderboard_cubit.dart';
import '../levels/level_picker.dart';
import '../ui/art.dart';
import '../ui/drawing.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'end_panel.dart';
import 'game_bloc.dart';
import 'hud.dart';
import 'tutorial.dart';

/// Не обрезает сцену по краям: тени и затемнение уходят за пределы 400×700.
class _OpenViewport extends FixedResolutionViewport {
  _OpenViewport() : super(resolution: Vector2(400, 700));

  @override
  void clip(Canvas canvas) {}
}

/// Поле, шапка и кнопки. Скрываются, пока открыт экран уровней.
class _Scene extends PositionComponent with HasVisibility {
  _Scene(Component content) : super(children: [content]);
}

/// Сцена: показывает состояние [GameBloc] и сообщает ему о действиях игрока.
class Match3Game extends FlameGame {
  Match3Game({required this.bloc, this.leaderboard, this.playSound})
    : super(camera: CameraComponent(viewport: _OpenViewport()));

  final GameBloc bloc;

  /// Без адреса сервера таблицы нет, и её кнопки не показываются.
  final LeaderboardCubit? leaderboard;

  /// Имя слоя с таблицей лидеров поверх сцены.
  static const leaderboardOverlay = 'leaderboard';

  /// Имя слоя, который спрашивает имя до первой партии на рекорд.
  static const nameOverlay = 'name';

  /// Проигрывает файл из assets/audio. Без него игра беззвучна.
  final void Function(String file, double volume)? playSound;

  late _Scene _scene;
  late BoardView board;
  int? _shownLevel;
  Tutorial? _tutorial;
  EndPanel? _endPanel;
  late TextComponent _message;

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  Future<void> onLoad() async {
    await loadArt();
    camera.viewfinder.anchor = Anchor.topLeft;
    _build();
    await add(
      FlameBlocProvider<GameBloc, GameState>.value(
        value: bloc,
        children: [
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
                previous.replay.seed != state.replay.seed,
            // У другого уровня другие цели, и сцену надо собрать заново.
            onNewState: (state) =>
                state.level == _shownLevel ? _start(state) : _startOther(),
          ),
        ],
      ),
    );
    _askName();
  }

  /// Имя нужно только таблице, а в неё попадают лишь партии на рекорд.
  void _askName() {
    if (bloc.state.level != null || leaderboard == null) return;
    if (leaderboard!.state.name == null) overlays.add(nameOverlay);
  }

  void _startOther() {
    _build();
    _askName();
  }

  /// Собирает сцену заново. Партия хранится в [bloc] и от этого не меняется.
  void _build() {
    final GameState(:level, :rules, :grid) = bloc.state;
    _shownLevel = level;
    world.removeAll(world.children.toList());
    board = BoardView(onSwipe: (from, to) => bloc.add(SwapRequested(from, to)));
    _message = TextComponent(
      position: Vector2(200, 594),
      anchor: Anchor.center,
      textRenderer: textPaint(15),
    );
    // Подсказка нужна, пока игрок не прошёл и не пропустил первый уровень.
    _tutorial = null;
    if (level == 0 && bloc.stars.isEmpty) {
      final goal = rules.collect.keys.first;
      if (findTutorialMove(grid, goal) case final move?) {
        _tutorial = Tutorial(move, goal: goal, boardPosition: board.position);
      }
    }
    final buttons = <(String, DrawIcon, VoidCallback)>[
      ('Уровни', drawLevelsIcon, _openLevels),
      if (leaderboard != null) ('Лидеры', drawLeadersIcon, _openLeaderboard),
      (
        'Звук',
        (canvas, side) =>
            drawSoundIcon(canvas, side, isMuted: bloc.state.muted),
        () => bloc.add(const SoundToggled()),
      ),
    ];
    _scene = _Scene(
      FlameBlocProvider<GameBloc, GameState>.value(
        value: bloc,
        children: [
          Label(
            level == null ? 'На рекорд' : 'Уровень ${level + 1}',
            Vector2(24, 30),
            size: 20,
            weight: FontWeight.w700,
            anchor: Anchor.centerLeft,
          ),
          if (rules.score > 0) ScoreGoal(rules) else ...GoalCounter.row(rules),
          MovesCounter(),
          if (_tutorial == null) ..._chargeBar(),
          // Поверх шкал: ракеты вылетают за край поля.
          board,
          ?_tutorial,
          _message,
          for (final (i, (label, icon, onPressed)) in buttons.indexed)
            NavButton(
              label,
              index: i,
              count: buttons.length,
              draw: icon,
              onPressed: onPressed,
            ),
        ],
      ),
    );
    world.add(_scene);
    _start(bloc.state);
    if (bloc.state.phase.isOver) _showEnd(bloc.state);
  }

  static List<Component> _chargeBar() => [
    FillBar(
      position: Vector2(58, 546),
      size: Vector2(318, 8),
      value: (state) => state.charge / chargeGoal,
    ),
    Bolt(position: Vector2(20, 535), size: Vector2.all(30)),
  ];

  /// После первого удачного хода подсказка уступает место шкале заряда.
  void _endTutorial() {
    final tutorial = _tutorial;
    if (tutorial == null) return;
    _tutorial = null;
    tutorial.parent!.addAll(_chargeBar());
    tutorial.removeFromParent();
  }

  /// Экран уровней занимает место сцены, поэтому она на это время скрыта.
  void _openLevels() {
    _scene.isVisible = false;
    world.add(
      LevelPicker(
        stars: bloc.stars,
        current: bloc.state.level,
        onClose: () => _scene.isVisible = true,
        onSelect: (level) => bloc.add(GameStarted(level)),
      ),
    );
  }

  void _openLeaderboard() {
    leaderboard?.refresh();
    overlays.add(leaderboardOverlay);
  }

  /// Начинает партию на рекорд из таблицы лидеров. Идущую не прерывает.
  void playRecord() {
    overlays.remove(leaderboardOverlay);
    final GameState(:level, :phase) = bloc.state;
    if (level != null || phase.isOver) bloc.add(const GameStarted(null));
  }

  void _start(GameState state) {
    _endPanel?.removeFromParent();
    _endPanel = null;
    board.reset(state.grid, ice: state.ice);
    _say(_iceHint(state));
  }

  /// Лёд объясняется один раз: на первом уровне, где он встретился.
  String _iceHint(GameState state) {
    final GameState(:level, :rules) = state;
    if (level == null || level < bloc.stars.length) return '';
    bool isNew(bool Function(String line) matches) =>
        rules.ice.any(matches) &&
        !levels.take(level).any((level) => level.ice.any(matches));
    if (isNew((line) => line.contains('2'))) {
      return 'Двойной лёд раскрывается со второго раза';
    }
    return isNew((line) => line.contains('1'))
        ? 'Убирайте фигурки на льду, и он раскроется'
        : '';
  }

  Future<void> _playTurn(Turn turn) async {
    final (:first, :second, :steps) = turn;
    var score = bloc.state.score;
    _say('');
    if (steps.isNotEmpty) _endTutorial();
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
    if (step.multiplier > 1) {
      world.add(MultiplierBadge(step.multiplier));
    }
    if (step.effect != null) {
      _play('charge');
    } else if (step.chain > 0) {
      _play('chain_${min(step.chain, 6)}');
    }
    final bombs = step.shots.where((shot) => shot.bonus == Bonus.bomb).length;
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
    final won = state.phase == GamePhase.won;
    _play(won ? 'win' : 'lose');
    _showEnd(state);
  }

  void _showEnd(GameState state) {
    final isRecordGame = state.level == null;
    world.add(
      _endPanel = EndPanel(
        state,
        onEvent: bloc.add,
        onLeaderboard: isRecordGame && leaderboard != null
            ? _openLeaderboard
            : null,
      ),
    );
  }

  /// Ноты тише бонусов: удар бомбы должен быть слышен поверх них.
  void _play(String name, {double volume = 0.75}) {
    if (!bloc.state.muted) playSound?.call('$name.wav', volume);
  }
}

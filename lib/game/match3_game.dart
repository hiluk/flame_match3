import 'dart:async';
import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:match3_rules/match3_rules.dart';

import '../leaderboard/leaderboard_button.dart';
import '../leaderboard/leaderboard_cubit.dart';
import '../skins/skin.dart';
import '../skins/skin_cubit.dart';
import '../skins/skin_picker.dart';
import '../ui/art.dart';
import 'board_view.dart';
import 'end_panel.dart';
import 'game_bloc.dart';
import 'hud.dart';

/// Не обрезает сцену по краям: тени и затемнение уходят за пределы 400×700.
class _OpenViewport extends FixedResolutionViewport {
  _OpenViewport() : super(resolution: Vector2(400, 700));

  @override
  void clip(Canvas canvas) {}
}

/// Сцена: показывает состояние [GameBloc] и сообщает ему о действиях игрока.
class Match3Game extends FlameGame {
  Match3Game({
    required this.bloc,
    required this.skins,
    this.leaderboard,
    this.playSound,
  }) : shownSkin = ValueNotifier(skins.state),
       super(camera: CameraComponent(viewport: _OpenViewport()));

  final GameBloc bloc;
  final SkinCubit skins;

  /// Без адреса сервера таблицы нет, и её кнопки не показываются.
  final LeaderboardCubit? leaderboard;

  /// Имя слоя с таблицей лидеров поверх сцены.
  static const leaderboardOverlay = 'leaderboard';

  /// Имя слоя, который спрашивает имя до первой партии.
  static const nameOverlay = 'name';

  /// Стиль, в котором нарисована сцена. Отстаёт от выбранного, пока грузятся
  /// картинки и доигрывается ход.
  final ValueNotifier<Skin> shownSkin;
  Skin? _loadedSkin;
  StreamSubscription<Skin>? _skinChanges;

  /// Проигрывает файл из assets/audio. Без него игра беззвучна.
  final void Function(String file, double volume)? playSound;

  late BoardView board;
  late TextComponent _message;

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  Future<void> onLoad() async {
    await shownSkin.value.load();
    camera.viewfinder.anchor = Anchor.topLeft;
    _build();
    // Слушатели живут отдельно от сцены, чтобы при смене стиля не пропустить ход.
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
                previous.phase.isOver && !state.phase.isOver,
            onNewState: _start,
          ),
        ],
      ),
    );
    _skinChanges = skins.stream.listen(_prepare);
    if (leaderboard case final leaderboard?
        when leaderboard.state.name == null) {
      overlays.add(nameOverlay);
    }
  }

  @override
  void onRemove() {
    _skinChanges?.cancel();
    super.onRemove();
  }

  Future<void> _prepare(Skin skin) async {
    await skin.load();
    if (skins.state == skin) _loadedSkin = skin;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final skin = _loadedSkin;
    // Посреди хода фишки ещё движутся, поэтому сцена ждёт его конца.
    if (skin == null || bloc.state.phase == GamePhase.resolving) return;
    _loadedSkin = null;
    if (skin == shownSkin.value) return;
    shownSkin.value = skin;
    _build();
  }

  /// Собирает сцену заново. Партия хранится в [bloc] и от этого не меняется.
  void _build() {
    final skin = shownSkin.value;
    world.removeAll(world.children.toList());
    board = BoardView(
      skin,
      onSwipe: (from, to) => bloc.add(SwapRequested(from, to)),
    );
    _message = TextComponent(
      position: Vector2(200, 612),
      anchor: Anchor.center,
      textRenderer: skin.text(13),
    );
    world.add(
      FlameBlocProvider<GameBloc, GameState>.value(
        value: bloc,
        children: [
          Label(skin, 'Очки', Vector2(24, 47), anchor: Anchor.centerLeft),
          HudText(
            position: Vector2(22, 84),
            anchor: Anchor.centerLeft,
            textRenderer: skin.text(skin.scoreSize, bold: true),
            label: (state) => '${state.score}',
          ),
          Picture(
            skin,
            'progress_track',
            position: Vector2(24, 124),
            size: Vector2(236, 14),
          ),
          FillBar(
            skin,
            'progress_fill',
            position: Vector2(27, 127),
            size: Vector2(230, 8),
            value: (state) => state.score / goalScore,
          ),
          Label(
            skin,
            '$goalScore',
            Vector2(260, 151),
            anchor: Anchor.centerRight,
          ),
          Picture(
            skin,
            'moves',
            position: Vector2(242, 2),
            size: Vector2.all(176),
          ),
          HudText(
            position: Vector2(330, 78),
            anchor: Anchor.center,
            textRenderer: skin.text(36, color: skin.movesInk, bold: true),
            label: (state) => '${state.movesLeft}',
          ),
          Label(skin, 'Ходы', Vector2(330, 110), color: skin.movesInk),
          Picture(
            skin,
            'charge_track',
            position: Vector2(46, 566),
            size: Vector2(330, 18),
          ),
          FillBar(
            skin,
            'charge_fill',
            position: Vector2(49, 569),
            size: Vector2(324, 12),
            value: (state) => state.charge / chargeGoal,
          ),
          Picture(
            skin,
            'bolt',
            position: Vector2(12, 552),
            size: Vector2.all(46),
          ),
          // Поверх шкал: ракеты вылетают за край поля.
          board,
          _message,
          SoundButton(skin),
          SkinButton(skin, onPressed: _openPicker),
          if (leaderboard != null)
            LeaderboardButton(skin, onPressed: _openLeaderboard),
        ],
      ),
    );
    _start(bloc.state);
    if (bloc.state.phase.isOver) _showEnd(bloc.state);
  }

  void _openPicker() => world.add(
    SkinPicker(shownSkin.value, selected: skins.state, onSelect: skins.select),
  );

  void _openLeaderboard() {
    leaderboard?.refresh();
    overlays.add(leaderboardOverlay);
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
    if (step.multiplier > 1) {
      world.add(MultiplierBadge(shownSkin.value, step.multiplier));
    }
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
    final won = state.phase == GamePhase.won;
    _play(won ? 'win' : 'lose');
    leaderboard?.finishGame(state.replay, state.score);
    _showEnd(state);
  }

  void _showEnd(GameState state) {
    void restart() => bloc.add(const RestartRequested());
    world.add(
      EndPanel(
        shownSkin.value,
        state,
        onRestart: restart,
        onLeaderboard: leaderboard == null ? null : _openLeaderboard,
      ),
    );
  }

  /// Ноты тише бонусов: удар бомбы должен быть слышен поверх них.
  void _play(String name, {double volume = 0.75}) {
    if (!bloc.state.muted) playSound?.call('$name.wav', volume);
  }
}

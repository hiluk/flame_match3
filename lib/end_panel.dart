import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/foundation.dart';

import 'art.dart';
import 'game_bloc.dart';
import 'package:match3_rules/match3_rules.dart';
import 'skin.dart';
import 'skin_cubit.dart';

/// Окно итога. Если победа открыла стиль [opened], предлагает его примерить.
class EndPanel extends PositionComponent {
  EndPanel(
    this.skin,
    this.state,
    this.progress, {
    required this.opened,
    required this.onRestart,
    required this.onTryOn,
    this.onLeaderboard,
  }) : super(size: Vector2(400, 700), priority: 10);

  final Skin skin;
  final GameState state;
  final SkinState progress;
  final Skin? opened;
  final VoidCallback onRestart;
  final void Function(Skin skin) onTryOn;

  /// Открывает таблицу лидеров поверх окна. Null, если таблицы нет.
  final VoidCallback? onLeaderboard;

  @override
  Future<void> onLoad() async {
    final won = state.phase == GamePhase.won;
    await opened?.loadGems();
    await addAll([
      Veil(skin),
      window(skin),
      for (final (i, (x, y, size)) in const [
        (98.0, 266.0, 80.0),
        (200.0, 240.0, 112.0),
        (302.0, 266.0, 80.0),
      ].indexed)
        Picture(
            skin,
            won ? 'star_full' : 'star_empty',
            position: Vector2(x, y),
            size: Vector2.all(size),
            anchor: Anchor.center,
          )
          ..scale = Vector2.zero()
          ..add(popIn(delay: 0.12 * i)),
      if (opened case final opened?) ..._gift(opened) else ..._result(won),
    ]);
  }

  Label _line(String text, double y, double size, {bool bold = false}) => Label(
    skin,
    text,
    Vector2(200, y),
    fontSize: size,
    color: skin.windowInk,
    bold: bold,
  );

  List<Component> _result(bool won) {
    final GameState(:score, :best, :isRecord) = state;
    final next = progress.next;
    // Ссылка на таблицу занимает место под кнопкой.
    final lift = onLeaderboard == null ? 0.0 : 24.0;
    return [
      _line(
        won ? 'Победа!' : 'Ходы закончились',
        342 - lift / 2,
        won ? 26 : 19,
        bold: true,
      ),
      // Счёт кратен pointsPerGem, поэтому слово всегда «очков».
      _line(
        won ? 'Набрано $score очков' : 'Не хватило ${goalScore - score} очков',
        378 - lift * 0.75,
        15,
      ),
      _line(
        isRecord ? 'Новый рекорд: $best' : 'Лучший результат: $best',
        402 - lift,
        12,
      ),
      if (won && next != null)
        _line(
          '«${next.title}»: ещё ${winsText(next.wins - progress.wins)}',
          424 - lift,
          12,
        ),
      PillButton(
        skin,
        'Ещё раз',
        position: Vector2(90, 444 - lift),
        onPressed: () => _close(onRestart),
      ),
      if (onLeaderboard case final open?)
        TextLink(
          _line('Таблица лидеров', 0, 13),
          center: Vector2(200, 499),
          onPressed: open,
        ),
    ];
  }

  List<Component> _gift(Skin opened) => [
    _line('Победа!', 322, 24, bold: true),
    _line('Новый стиль: ${opened.title}', 350, 13),
    for (final (i, color) in GemColor.values.indexed)
      SpriteComponent(
          sprite: opened.gem(color),
          position: Vector2(100 + 50.0 * i, 386),
          size: Vector2.all(54),
          anchor: Anchor.center,
          paint: smoothPaint(),
        )
        ..scale = Vector2.zero()
        ..add(popIn(delay: 0.4 + 0.07 * i)),
    PillButton(
      skin,
      'Примерить',
      position: Vector2(90, 416),
      onPressed: () => _close(() => onTryOn(opened)),
    ),
    TextLink(
      _line('Играть дальше', 0, 13),
      center: Vector2(200, 497),
      onPressed: () => _close(onRestart),
    ),
  ];

  void _close(VoidCallback then) {
    removeFromParent();
    then();
  }
}

/// Надпись-кнопка с полем для пальца.
class TextLink extends PositionComponent with TapCallbacks {
  TextLink(
    this.label, {
    required Vector2 center,
    required this.onPressed,
    Vector2? size,
  }) : super(
         position: center,
         size: size ?? Vector2(200, 38),
         anchor: Anchor.center,
       );

  final Label label;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() async => add(label..position = size / 2);

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

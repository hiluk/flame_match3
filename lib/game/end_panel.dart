import 'package:flame/components.dart';
import 'package:flutter/foundation.dart';
import 'package:match3_rules/match3_rules.dart';

import '../skins/skin.dart';
import '../ui/art.dart';
import '../ui/texts.dart';
import 'game_bloc.dart';

/// Окно итога.
class EndPanel extends PositionComponent {
  EndPanel(this.skin, this.state, {required this.onEvent, this.onLeaderboard})
    : super(size: Vector2(400, 700), priority: 10);

  final Skin skin;
  final GameState state;

  /// Получает выбор игрока: ещё раз, дальше или пропустить уровень.
  final void Function(GameEvent event) onEvent;

  /// Открывает таблицу лидеров поверх окна. Null, если таблицы нет.
  final VoidCallback? onLeaderboard;

  @override
  Future<void> onLoad() async {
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
            i < state.stars ? 'star_full' : 'star_empty',
            position: Vector2(x, y),
            size: Vector2.all(size),
            anchor: Anchor.center,
          )
          ..scale = Vector2.zero()
          ..add(popIn(delay: 0.12 * i)),
      ...state.level == null ? _record() : _level(),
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

  Label _title(String text, double y) =>
      _line(text, y, text.length > 12 ? 19 : 26, bold: true);

  PillButton _button(String label, double y, GameEvent event) => PillButton(
    skin,
    label,
    position: Vector2(90, y),
    onPressed: () => _close(event),
  );

  /// Ссылка под кнопкой.
  TextLink _link(String text, VoidCallback onPressed) => TextLink(
    _line(text, 0, 13),
    center: Vector2(200, 499),
    onPressed: onPressed,
  );

  List<Component> _record() {
    final GameState(:score, :best, :isRecord) = state;
    final won = state.phase == GamePhase.won;
    // Ссылка на таблицу занимает место под кнопкой.
    final lift = onLeaderboard == null ? 0.0 : 24.0;
    return [
      _title(won ? 'Победа!' : 'Ходы закончились', 342 - lift / 2),
      // Счёт кратен pointsPerGem, поэтому слово всегда «очков».
      _line(
        won ? 'Набрано $score очков' : 'Не хватило ${goalScore - score} очков',
        378 - lift * 0.75,
        15,
      ),
      _line(
        '${isRecord ? 'Новый рекорд' : 'Лучший результат'}: '
        '${best!.score}, ${movesText(best.replay.moves.length)}',
        402 - lift,
        12,
      ),
      _button('Ещё раз', 444 - lift, const RestartRequested()),
      if (onLeaderboard case final open?) _link('Таблица лидеров', open),
    ];
  }

  List<Component> _level() {
    final GameState(:level, :nextLevel, :rules, :movesLeft, :stars) = state;
    if (state.phase == GamePhase.lost) {
      return [
        _title('Ходы закончились', 330),
        _line(_missing(), 360, 15),
        _button('Ещё раз', 420, const RestartRequested()),
        if (state.canSkip)
          _link(
            'Открыть следующий уровень',
            () => _close(const LevelSkipped()),
          ),
      ];
    }
    return [
      _title(
        nextLevel == null
            ? 'Все уровни пройдены!'
            : 'Уровень ${level! + 1} пройден!',
        330,
      ),
      _line('Ходов в запасе: $movesLeft', 360, 15),
      if (stars < 3)
        _line('Три звезды — от ${rules.threeStars} в запасе', 382, 12),
      nextLevel == null
          ? _button('На рекорд', 420, const GameStarted(null))
          : _button('Дальше', 420, GameStarted(nextLevel)),
      _link('Ещё раз', () => _close(const RestartRequested())),
    ];
  }

  /// Чего не хватило до победы.
  String _missing() {
    int total(Map<Object, int> left) =>
        left.values.fold(0, (sum, count) => sum + count);
    final points = state.rules.score - state.score;
    final gems = total(state.toCollect), ice = total(state.ice);
    return 'Осталось: ${[if (points > 0) 'очков $points', if (gems > 0) 'фишек $gems', if (ice > 0) 'льда $ice'].join(', ')}';
  }

  void _close(GameEvent event) {
    removeFromParent();
    onEvent(event);
  }
}

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart';
import 'package:match3_rules/match3_rules.dart';

import '../skins/skin.dart';
import '../ui/art.dart';
import '../ui/texts.dart';
import 'game_bloc.dart';

/// Окно итога.
class EndPanel extends PositionComponent {
  EndPanel(this.skin, this.state, {required this.onRestart, this.onLeaderboard})
    : super(size: Vector2(400, 700), priority: 10);

  final Skin skin;
  final GameState state;
  final VoidCallback onRestart;

  /// Открывает таблицу лидеров поверх окна. Null, если таблицы нет.
  final VoidCallback? onLeaderboard;

  @override
  Future<void> onLoad() async {
    final won = state.phase == GamePhase.won;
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
      ..._result(won),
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
        '${isRecord ? 'Новый рекорд' : 'Лучший результат'}: '
        '${best!.score}, ${movesText(best.replay.moves.length)}',
        402 - lift,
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

  void _close(VoidCallback then) {
    removeFromParent();
    then();
  }
}

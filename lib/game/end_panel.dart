import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/art.dart';
import '../ui/drawing.dart';
import '../ui/texts.dart';
import '../ui/theme.dart';
import 'game_bloc.dart';

/// Окно итога. Исчезает, когда начинается следующая партия.
class EndPanel extends PositionComponent {
  EndPanel(this.state, {required this.onEvent, this.onLeaderboard})
    : super(size: Vector2(400, 700), priority: 10);

  final GameState state;

  /// Получает выбор игрока: ещё раз, дальше или пропустить уровень.
  final void Function(GameEvent event) onEvent;

  /// Открывает таблицу лидеров поверх окна. Null, если таблицы нет.
  final VoidCallback? onLeaderboard;

  /// Края содержимого и середина окна.
  static const _left = 28.0, _inner = 296.0, _middle = 176.0;

  @override
  Future<void> onLoad() {
    final isWon = state.phase == GamePhase.won;
    final (height, content) = switch ((state.level, isWon)) {
      (null, true) => _wonRecord(),
      (null, false) => _lostRecord(),
      (final level?, true) => _wonLevel(level),
      (_, false) => _lostLevel(),
    };
    return addAll([
      Veil(),
      Sheet(
        position: Vector2(24, isWon ? 132 : 112),
        size: Vector2(352, height),
        fold: 22,
        children: [...content, if (isWon) ..._stars()],
      ),
    ]);
  }

  List<Component> _stars() {
    final stars = [
      for (final (i, (x, y, side)) in const [
        (78.0, 8.0, 92.0),
        (176.0, -8.0, 128.0),
        (274.0, 8.0, 92.0),
      ].indexed)
        Star(isEarned: i < state.stars, side: side, position: Vector2(x, y)),
    ];
    for (final (i, star) in stars.indexed) {
      popIn(star, delay: 0.12 * i);
    }
    return stars;
  }

  static Label _title(String text, double y) => Label(
    text,
    Vector2(_middle, y),
    size: text.length > 18 ? 24 : 28,
    weight: FontWeight.w800,
  );

  static Label _line(String text, double y, [double size = 15]) =>
      Label(text, Vector2(_middle, y), size: size);

  SheetButton _button(String label, double y, GameEvent event) => SheetButton(
    label,
    position: Vector2(_left, y),
    width: _inner,
    onPressed: () => onEvent(event),
  );

  static SheetButton _second(String label, double y, VoidCallback onPressed) =>
      SheetButton(
        label,
        position: Vector2(_left, y),
        width: _inner,
        isPrimary: false,
        onPressed: onPressed,
      );

  (double, List<Component>) _wonLevel(int level) {
    final GameState(:nextLevel, :rules, :movesLeft, :stars) = state;
    return (
      436,
      [
        _title(
          nextLevel == null
              ? 'Все уровни пройдены!'
              : 'Уровень ${level + 1} пройден!',
          94,
        ),
        _line(
          switch (movesLeft) {
            0 => 'Ходов не осталось',
            1 => 'Остался 1 ход',
            _ => 'Осталось ${movesText(movesLeft)}',
          },
          133,
          18,
        ),
        ..._starSteps(),
        _line(switch (stars) {
          1 => 'Для второй звезды нужно ${rules.twoStars}',
          2 => 'Для третьей звезды нужно ${rules.threeStars}',
          _ => 'Все три звезды собраны',
        }, 271),
        nextLevel == null
            ? _button('На рекорд', 296, const GameStarted(null))
            : _button('Дальше', 296, GameStarted(nextLevel)),
        _second('Ещё раз', 368, () => onEvent(const RestartRequested())),
      ],
    );
  }

  /// Шкала сбережённых ходов и отметки, где даются звёзды.
  List<Component> _starSteps() {
    final GameState(:rules, :movesLeft) = state;
    final step = (_inner + _SegmentBar.wideGap) / rules.threeStars;
    return [
      _SegmentBar(
        y: 176,
        done: movesLeft,
        total: rules.threeStars,
        gap: _SegmentBar.wideGap,
        color: Palette.yellow,
      ),
      for (final needed in [rules.twoStars, rules.threeStars])
        for (final x in [_left + (needed - 0.5) * step - 2]) ...[
          Star(
            isEarned: movesLeft >= needed,
            side: 22,
            position: Vector2(x, 217),
          ),
          Label('$needed', Vector2(x, 239), size: 14, weight: FontWeight.w700),
        ],
    ];
  }

  (double, List<Component>) _lostLevel() {
    final (:text, :done, :total) = _progress();
    return (
      state.canSkip ? 446 : 384,
      [
        _title('Ходы закончились', 50),
        _line(text, 95, 17),
        _SegmentBar(y: 126, done: done, total: total, color: Palette.melted),
        ..._missing(),
        _button('Ещё раз', 290, const RestartRequested()),
        if (state.canSkip)
          _second(
            'Открыть следующий уровень',
            366,
            () => onEvent(const LevelSkipped()),
          ),
      ],
    );
  }

  /// Насколько выполнена первая из невыполненных целей.
  ({String text, int done, int total}) _progress() {
    final GameState(:rules, :score, :ice, :toCollect) = state;
    if (ice.isNotEmpty) {
      final total = rules.ice.join().replaceAll('.', '').length;
      final done = total - ice.length;
      return (
        text: 'Раскрыто клеток льда: $done из $total',
        done: done,
        total: total,
      );
    }
    if (rules.score > 0) {
      return (
        text: 'Набрано очков: $score из ${rules.score}',
        done: score,
        total: rules.score,
      );
    }
    final total = rules.collect.values.reduce((a, b) => a + b);
    final done = total - toCollect.values.reduce((a, b) => a + b);
    return (text: 'Собрано фигурок: $done из $total', done: done, total: total);
  }

  /// Чего не хватило: сами клетки льда, если их мало, или картинки с числами.
  List<Component> _missing() {
    final GameState(:rules, :score, :ice, :toCollect) = state;
    if (rules.score > 0) {
      return [
        _line('Не хватило', 190),
        Label(
          '${rules.score - score}',
          Vector2(_middle, 232),
          size: 42,
          weight: FontWeight.w800,
        ),
      ];
    }
    final colors = [
      for (final MapEntry(:key, :value) in toCollect.entries)
        if (value > 0) (Piece(key, side: 48) as PositionComponent, value),
    ];
    final layers = ice.values.toList()..sort();
    final doubles = layers.where((count) => count > 1).length;
    if (colors.isEmpty && layers.length <= 5) {
      return [
        _line(
          'Осталось ${layers.length}${doubles > 0 ? ', двойных $doubles' : ''}',
          181,
        ),
        for (final (i, count) in layers.indexed)
          DrawnIcon(
            (canvas, side) =>
                drawIce(canvas, Offset.zero & Size.square(side), layers: count),
            side: 50,
            position: Vector2(
              _middle + 54 * (i - (layers.length - 1) / 2),
              231,
            ),
          ),
      ];
    }
    final goals = [
      ...colors,
      if (layers.isNotEmpty)
        (
          DrawnIcon(
            (canvas, side) => drawIceIcon(canvas, side, hasDouble: doubles > 0),
            side: 48,
            position: Vector2.zero(),
          ),
          layers.length,
        ),
    ];
    return [
      _line('Осталось', 176),
      for (final (i, (icon, count)) in goals.indexed)
        for (final x in [_middle + 72 * (i - (goals.length - 1) / 2)]) ...[
          icon..position = Vector2(x, 217),
          Label('$count', Vector2(x, 259), size: 22, weight: FontWeight.w800),
        ],
    ];
  }

  (double, List<Component>) _wonRecord() => (
    onLeaderboard == null ? 260 : 322,
    [
      _title('Победа!', 94),
      // Счёт кратен pointsPerGem, поэтому слово всегда «очков».
      _line('Набрано ${state.score} очков', 130, 18),
      _line(_best(), 158),
      ..._recordButtons(182),
    ],
  );

  (double, List<Component>) _lostRecord() => (
    onLeaderboard == null ? 288 : 350,
    [
      _title('Ходы закончились', 50),
      _line('Не хватило ${goalScore - state.score} очков', 95, 17),
      _SegmentBar(
        y: 126,
        done: state.score,
        total: goalScore,
        color: Palette.yellow,
      ),
      _line(_best(), 178),
      ..._recordButtons(206),
    ],
  );

  String _best() {
    final GameState(:best, :isRecord) = state;
    return '${isRecord ? 'Новый рекорд' : 'Лучший результат'}: '
        '${best!.score}, ${movesText(best.replay.moves.length)}';
  }

  List<Component> _recordButtons(double y) => [
    _button('Ещё раз', y, const RestartRequested()),
    if (onLeaderboard case final open?)
      _second('Таблица лидеров', y + 72, open),
  ];
}

/// Шкала из кусочков бумаги. Большие числа рисует сплошной.
class _SegmentBar extends PositionComponent {
  _SegmentBar({
    required double y,
    required this.done,
    required this.total,
    required this.color,
    this.gap = 1,
  }) : super(
         position: Vector2(EndPanel._left, y),
         size: Vector2(EndPanel._inner, 24),
       );

  static const wideGap = 4.0, _maxSegments = 60;

  final int done, total;
  final double gap;
  final Color color;

  @override
  void render(Canvas canvas) {
    final empty = Paint()..color = Palette.emptySegment;
    final filled = Paint()..color = color;
    if (total > _maxSegments) {
      canvas
        ..drawRect(size.toRect(), empty)
        ..drawRect(
          Rect.fromLTWH(0, 0, width * (done / total).clamp(0, 1), height),
          filled,
        );
      return;
    }
    final step = (width + gap) / total;
    for (var i = 0; i < total; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * step, 0, step - gap, height),
        i < done ? filled : empty,
      );
    }
  }
}

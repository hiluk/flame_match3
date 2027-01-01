import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:match3_rules/leaderboard_rules.dart';
import 'package:match3_rules/match3_rules.dart';

import '../ui/backdrop.dart';
import '../ui/drawing.dart';
import '../ui/texts.dart';
import '../ui/theme.dart';
import 'leaderboard_api.dart';
import 'leaderboard_cubit.dart';

/// Экран таблицы лидеров.
class LeaderboardPanel extends StatefulWidget {
  const LeaderboardPanel({
    super.key,
    required this.cubit,
    required this.onClose,
    required this.onPlay,
  });

  final LeaderboardCubit cubit;
  final VoidCallback onClose;

  /// Закрывает таблицу и начинает партию на рекорд.
  final VoidCallback onPlay;

  @override
  State<LeaderboardPanel> createState() => _LeaderboardPanelState();
}

class _LeaderboardPanelState extends State<LeaderboardPanel> {
  bool _isRenaming = false;

  void _setRenaming({required bool isRenaming}) =>
      setState(() => _isRenaming = isRenaming);

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(child: Backdrop()),
      _Scene(
        child: BlocBuilder<LeaderboardCubit, LeaderboardState>(
          bloc: widget.cubit,
          builder: (context, state) => Stack(
            children: [
              Positioned(
                left: 24,
                top: 22,
                child: Text(
                  'Таблица лидеров',
                  style: textStyle(28, weight: FontWeight.w800),
                ),
              ),
              Positioned(
                left: 340,
                top: 14,
                child: IconButton(
                  onPressed: widget.onClose,
                  tooltip: 'Закрыть',
                  iconSize: 24,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const CustomPaint(
                    size: Size.square(24),
                    painter: _IconPainter(drawCloseIcon),
                  ),
                ),
              ),
              // Прежняя таблица остаётся на экране, пока грузится новая.
              if (state.status == LeaderboardStatus.failed)
                _failure()
              else if (state.top.isEmpty)
                Positioned.fill(
                  child: Center(
                    child: state.status == LeaderboardStatus.loading
                        ? const CircularProgressIndicator(color: Palette.ink)
                        : const Text('Пока никого. Станьте первым!'),
                  ),
                )
              else
                ..._table(state.top),
              if (state.status != LeaderboardStatus.failed) ...[
                Positioned(
                  left: 24,
                  top: 562,
                  width: 352,
                  height: 44,
                  child: _nameLine(state),
                ),
                Positioned(
                  left: 20,
                  top: 612,
                  child: _SheetButton(
                    'Играть на рекорд',
                    width: 360,
                    onPressed: widget.onPlay,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (_isRenaming)
        NamePanel(
          name: widget.cubit.state.name,
          submitText: 'Сохранить',
          skipText: 'Отмена',
          onSubmit: (name) {
            widget.cubit.rename(name);
            _setRenaming(isRenaming: false);
          },
          onSkip: () => _setRenaming(isRenaming: false),
        ),
    ],
  );

  Widget _failure() => Positioned(
    left: 20,
    top: 190,
    child: _Sheet(
      size: const Size(360, 260),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          children: [
            const SizedBox(height: 52),
            Text(
              'Таблица не загрузилась',
              style: textStyle(22, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text('Проверьте интернет', style: textStyle(16)),
            const SizedBox(height: 36),
            _SheetButton(
              'Повторить',
              width: 304,
              onPressed: widget.cubit.refresh,
            ),
          ],
        ),
      ),
    ),
  );

  /// Сколько не хватает до призового места и имя, которое можно сменить.
  Widget _nameLine(LeaderboardState state) {
    final name = state.name;
    if (name == null) {
      return TextButton(
        onPressed: () => _setRenaming(isRenaming: true),
        child: Text(
          'Назовите себя, чтобы попасть в таблицу',
          style: textStyle(
            15,
            weight: FontWeight.w600,
          ).copyWith(decoration: TextDecoration.underline),
        ),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            _standing(state.top) ?? 'Вы играете как $name',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle(16, weight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: 'Сменить имя',
          onPressed: () => _setRenaming(isRenaming: true),
          icon: const Icon(Icons.edit, size: 18, color: Palette.ink),
        ),
      ],
    );
  }

  static String? _standing(List<Leader> top) {
    final you = top.where((leader) => leader.isYou).firstOrNull;
    if (you == null) return null;
    if (you.rank <= _Podium.places) return 'Ваше место: ${you.rank}';
    final third = top[_Podium.places - 1];
    final moves = you.moves - third.moves;
    // При равных ходах выше тот, у кого больше очков.
    return 'До третьего места '
        '${moves > 0 ? movesText(moves) : '${third.score - you.score} очков'}';
  }

  List<Widget> _table(List<Leader> top) {
    final rest = top.skip(_Podium.places).toList();
    // Своя строка, до которой пришлось бы листать, закреплена внизу.
    final hidden = rest
        .skip(_visibleRows)
        .where((leader) => leader.isYou)
        .firstOrNull;
    return [
      Positioned(
        left: 24,
        top: 62,
        child: Text(
          '${Level.record.score} очков за меньшее число ходов',
          style: textStyle(15),
        ),
      ),
      Positioned(
        left: 20,
        top: 100,
        child: _Podium(top.take(_Podium.places).toList()),
      ),
      if (rest.isNotEmpty)
        Positioned(
          left: 20,
          top: 282,
          child: _Sheet(
            size: const Size(360, 274),
            child: Column(
              children: [
                _Row(
                  rank: '',
                  name: 'Игрок',
                  moves: 'Ходы',
                  score: 'Очки',
                  style: textStyle(14),
                  height: 36,
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (final leader in rest)
                        if (leader != hidden) _leader(leader),
                    ],
                  ),
                ),
                if (hidden != null) _leader(hidden),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
    ];
  }

  /// Сколько строк видно без прокрутки.
  static const _visibleRows = 5;

  static Widget _leader(Leader leader) => _Row(
    rank: '${leader.rank}',
    name: leader.name,
    moves: '${leader.moves}',
    score: '${leader.score}',
    style: textStyle(
      17,
      weight: leader.isYou ? FontWeight.w700 : FontWeight.w500,
    ),
    height: 46,
    color: leader.isYou ? Palette.yellow : null,
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.rank,
    required this.name,
    required this.moves,
    required this.score,
    required this.style,
    required this.height,
    this.color,
  });

  final String rank, name, moves, score;
  final TextStyle style;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    color: color,
    padding: const EdgeInsets.fromLTRB(20, 0, 28, 0),
    child: DefaultTextStyle(
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              rank,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(child: Text(name)),
          SizedBox(width: 56, child: Text(moves, textAlign: TextAlign.right)),
          SizedBox(width: 64, child: Text(score, textAlign: TextAlign.right)),
        ],
      ),
    ),
  );
}

/// Первые три места на бумажных кубах.
class _Podium extends StatelessWidget {
  const _Podium(this.leaders);

  static const places = 3;

  /// Ширина куба, нижний край и место под имя над ним.
  static const _width = 116.0, _base = 168.0, _caption = 42.0;

  static const _steps = [
    (left: 122.0, height: 116.0, color: Palette.yellow),
    (left: 2.0, height: 84.0, color: Color(0xFFB9C4DA)),
    (left: 242.0, height: 62.0, color: Color(0xFFE08A5B)),
  ];

  final List<Leader> leaders;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 360,
    height: _base + 4,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (i, leader) in leaders.indexed)
          if (_steps[i] case (:final left, :final height, :final color)) ...[
            Positioned(
              left: left,
              top: _base - height,
              child: CustomPaint(
                size: Size(_width, height),
                painter: _CubePainter(color),
              ),
            ),
            Positioned(
              left: left,
              top: _base - height - _caption,
              width: _width,
              child: Column(
                children: [
                  Text(
                    leader.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle(16, weight: FontWeight.w700),
                  ),
                  Text(movesText(leader.moves), style: textStyle(14)),
                ],
              ),
            ),
            Positioned(
              left: left,
              top: _base - height + 26,
              width: _width,
              height: height - 26,
              child: Center(
                child: Text(
                  '${leader.rank}',
                  style: textStyle(
                    height > 70 ? 32 : 24,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
      ],
    ),
  );
}

class _CubePainter extends CustomPainter {
  const _CubePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    final middle = width / 2;
    void face(List<Offset> points, Color color) => canvas.drawPath(
      Path()..addPolygon(points, true),
      Paint()..color = color,
    );
    face([
      const Offset(0, 14),
      Offset(middle, 26),
      Offset(middle, height),
      Offset(0, height),
    ], Color.lerp(color, Colors.white, 0.08)!);
    face([
      Offset(middle, 26),
      Offset(width, 14),
      Offset(width, height),
      Offset(middle, height),
    ], Color.lerp(color, Colors.black, 0.05)!);
    face([
      const Offset(0, 14),
      Offset(middle, 2),
      Offset(width, 14),
      Offset(middle, 26),
    ], Color.lerp(color, Colors.white, 0.25)!);
  }

  @override
  bool shouldRepaint(_CubePainter oldDelegate) => oldDelegate.color != color;
}

/// Окно с именем. Стоит вверху, чтобы клавиатура не закрыла кнопку.
class NamePanel extends StatelessWidget {
  const NamePanel({
    super.key,
    this.name,
    this.submitText = 'Начать',
    this.skipText = 'Играть без имени',
    required this.onSubmit,
    required this.onSkip,
  });

  final String? name;
  final String submitText, skipText;
  final void Function(String name) onSubmit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.veil,
    child: _Scene(
      child: Stack(
        children: [
          Positioned(
            left: 24,
            top: 20,
            child: _Sheet(
              size: const Size(352, 378),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: _NameForm(
                  name: name,
                  onSubmit: onSubmit,
                  builder: (controller, submit) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 28),
                      Center(
                        child: Text(
                          'Как вас зовут?',
                          maxLines: 1,
                          style: textStyle(28, weight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 42,
                        child: Text(
                          'Под этим именем ваш результат попадёт в таблицу лидеров',
                          textAlign: TextAlign.center,
                          style: textStyle(15).copyWith(height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Ваше имя',
                        style: textStyle(14, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      _NameField(controller: controller, onSubmit: submit),
                      const SizedBox(height: 20),
                      _SheetButton(submitText, width: 296, onPressed: submit),
                      const SizedBox(height: 14),
                      _SheetButton(
                        skipText,
                        width: 296,
                        isPrimary: false,
                        onPressed: onSkip,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Сцена 400×700 того же размера и на том же месте, что и у игры.
class _Scene extends StatelessWidget {
  const _Scene({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: GestureDetector(
      // Касания мимо окна не доходят до поля.
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Center(
        child: FittedBox(
          child: SizedBox(
            width: 400,
            height: 700,
            child: DefaultTextStyle(style: textStyle(15), child: child),
          ),
        ),
      ),
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.size, required this.child});

  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _SheetPainter(Palette.paper, fold: 22),
    child: SizedBox.fromSize(size: size, child: child),
  );
}

class _SheetPainter extends CustomPainter {
  const _SheetPainter(this.color, {this.fold = 0});

  final Color color;
  final double fold;

  @override
  void paint(Canvas canvas, Size size) =>
      drawSheet(canvas, size, color: color, fold: fold);

  @override
  bool shouldRepaint(_SheetPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fold != fold;
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.draw);

  final DrawIcon draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size.width);

  @override
  bool shouldRepaint(_IconPainter oldDelegate) => oldDelegate.draw != draw;
}

/// Такая же кнопка, как в сцене. Без [onPressed] бледная.
class _SheetButton extends StatelessWidget {
  const _SheetButton(
    this.label, {
    required this.width,
    required this.onPressed,
    this.isPrimary = true,
  });

  final String label;
  final double width;
  final VoidCallback? onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.45 : 1,
        child: CustomPaint(
          painter: _SheetPainter(isPrimary ? Palette.red : Palette.soft),
          child: SizedBox(
            width: width,
            height: isPrimary ? 60 : 48,
            child: Center(
              child: Text(
                label,
                style: isPrimary
                    ? textStyle(
                        20,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      )
                    : textStyle(16, weight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Хранит набранное имя. Пока оно не годится, submit в [builder] равен null.
class _NameForm extends StatefulWidget {
  const _NameForm({this.name, required this.onSubmit, required this.builder});

  final String? name;
  final void Function(String name) onSubmit;
  final Widget Function(TextEditingController controller, VoidCallback? submit)
  builder;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _controller,
    builder: (_, value, _) => widget.builder(
      _controller,
      playerName(value.text) == null ? null : () => widget.onSubmit(value.text),
    ),
  );
}

class _NameField extends StatelessWidget {
  const _NameField({required this.controller, required this.onSubmit});

  final TextEditingController controller;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: Palette.ink, width: 2),
    );
    return SizedBox(
      height: 52,
      child: TextField(
        controller: controller,
        autofocus: true,
        inputFormatters: [TextInputFormatter.withFunction(_fitName)],
        style: textStyle(18, weight: FontWeight.w600),
        cursorColor: Palette.red,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => onSubmit?.call(),
        decoration: const InputDecoration(
          filled: true,
          fillColor: Colors.white,
          hoverColor: Colors.transparent,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          enabledBorder: border,
          focusedBorder: border,
        ),
      ),
    );
  }
}

/// Обрезает лишнее по целым знакам, чтобы не разорвать эмодзи.
TextEditingValue _fitName(TextEditingValue _, TextEditingValue value) {
  // Пока набирается составной знак, править текст нельзя.
  if (value.isComposingRangeValid || !isNameTooLong(value.text)) return value;
  var text = value.text.characters;
  while (isNameTooLong(text.string)) {
    text = text.skipLast(1);
  }
  return TextEditingValue(
    text: text.string,
    selection: TextSelection.collapsed(offset: text.string.length),
  );
}

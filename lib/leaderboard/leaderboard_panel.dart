import 'package:flame/flame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:match3_rules/leaderboard_rules.dart';

import '../skins/skin.dart';
import '../ui/texts.dart';
import 'leaderboard_api.dart';
import 'leaderboard_cubit.dart';

class LeaderboardPanel extends StatelessWidget {
  const LeaderboardPanel({
    super.key,
    required this.skin,
    required this.cubit,
    required this.onClose,
  });

  /// Сколько строк видно без прокрутки.
  static const _visibleRows = 7;

  final Skin skin;
  final LeaderboardCubit cubit;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => _Window(
    skin: skin,
    onTapOutside: onClose,
    child: BlocBuilder<LeaderboardCubit, LeaderboardState>(
      bloc: cubit,
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          _NameForm(
            // После сохранения поле строится заново.
            key: ValueKey(state.name),
            name: state.name,
            onSubmit: cubit.rename,
            builder: (controller, submit) => _NameField(
              skin: skin,
              controller: controller,
              onSubmit: submit,
              suffixIcon: IconButton(
                tooltip: 'Сохранить имя',
                onPressed: submit,
                icon: Icon(Icons.check, color: skin.windowInk),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _table(state)),
        ],
      ),
    ),
  );

  Widget _header() => Row(
    children: [
      const Expanded(
        child: Text(
          'Таблица лидеров',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      IconButton(
        onPressed: onClose,
        tooltip: 'Закрыть',
        icon: Icon(Icons.close, color: skin.windowInk),
      ),
    ],
  );

  Widget _table(LeaderboardState state) {
    // Прежняя таблица остаётся на экране, пока грузится новая.
    if (state.top.isNotEmpty && state.status != LeaderboardStatus.failed) {
      // Своя строка, до которой пришлось бы листать, закреплена внизу.
      final hidden = state.top
          .where((leader) => leader.isYou && leader.rank > _visibleRows)
          .firstOrNull;
      return Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final leader in state.top)
                  if (leader != hidden) _row(leader),
              ],
            ),
          ),
          if (hidden != null) _row(hidden),
        ],
      );
    }
    return Center(
      child: switch (state.status) {
        LeaderboardStatus.loading => CircularProgressIndicator(
          color: skin.windowInk,
        ),
        LeaderboardStatus.ready => const Text('Пока никого. Станьте первым!'),
        LeaderboardStatus.failed => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Таблица не загрузилась'),
            TextButton(
              onPressed: cubit.refresh,
              child: Text(
                'Повторить',
                style: TextStyle(
                  fontFamily: skin.font,
                  color: skin.windowInk,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      },
    );
  }

  Widget _row(Leader leader) => Container(
    height: 28,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: leader.isYou ? skin.windowInk.withAlpha(28) : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        SizedBox(width: 28, child: Text('${leader.rank}')),
        Expanded(
          child: Text(
            leader.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: leader.isYou ? FontWeight.w700 : null),
          ),
        ),
        SizedBox(
          width: 74,
          child: Text(movesText(leader.moves), textAlign: TextAlign.right),
        ),
        SizedBox(
          width: 50,
          child: Text(
            '${leader.score}',
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// Спрашивает имя до первой партии. Без имени тоже можно играть: результат
/// подождёт, пока игрок не назовёт себя в таблице.
class NamePanel extends StatelessWidget {
  const NamePanel({
    super.key,
    required this.skin,
    required this.onSubmit,
    required this.onSkip,
  });

  final Skin skin;
  final void Function(String name) onSubmit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => _Window(
    skin: skin,
    child: _NameForm(
      onSubmit: onSubmit,
      builder: (controller, submit) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Как вас зовут?',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          const Text(
            'Под этим именем ваш результат\nпопадёт в таблицу лидеров',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.4),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _NameField(
              skin: skin,
              controller: controller,
              onSubmit: submit,
              autofocus: true,
            ),
          ),
          const SizedBox(height: 20),
          _StartButton(skin, onPressed: submit),
          const SizedBox(height: 4),
          TextButton(
            onPressed: onSkip,
            child: Text(
              'Играть без имени',
              style: TextStyle(
                fontFamily: skin.font,
                color: skin.windowInk,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Кнопка с той же картинкой, что у кнопок сцены.
class _StartButton extends StatelessWidget {
  const _StartButton(this.skin, {required this.onPressed});

  final Skin skin;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.5 : 1,
        child: SizedBox(
          width: 220,
          height: 60,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Поля картинки заняты тенью.
              Positioned(
                left: -28,
                top: -28,
                width: 276,
                height: 116,
                child: _picture(skin, 'button_normal'),
              ),
              Text(
                'Начать',
                style: TextStyle(
                  fontSize: 16,
                  color: skin.buttonInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _picture(Skin skin, String name) => RawImage(
  image: Flame.images.fromCache('${skin.name}/$name.webp'),
  fit: BoxFit.fill,
  filterQuality: FilterQuality.medium,
);

/// Окно того же размера и на том же месте, что окна сцены 400×700.
class _Window extends StatelessWidget {
  const _Window({required this.skin, required this.child, this.onTapOutside});

  final Skin skin;
  final Widget child;
  final VoidCallback? onTapOutside;

  @override
  Widget build(BuildContext context) => Material(
    color: skin.veil,
    child: DefaultTextStyle(
      style: TextStyle(
        fontFamily: skin.font,
        fontSize: 12,
        color: skin.windowInk,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapOutside,
            ),
          ),
          Center(
            child: FittedBox(
              child: SizedBox(
                width: 400,
                height: 700,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Поля картинки заняты тенью.
                    Positioned(
                      left: -52,
                      top: 98,
                      width: 504,
                      height: 514,
                      child: IgnorePointer(child: _picture(skin, 'window')),
                    ),
                    Positioned(
                      left: 40,
                      top: 190,
                      width: 320,
                      height: 330,
                      // Касания внутри окна его не закрывают.
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: child,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Хранит набранное имя. Пока оно не годится, submit в [builder] равен null.
class _NameForm extends StatefulWidget {
  const _NameForm({
    super.key,
    this.name,
    required this.onSubmit,
    required this.builder,
  });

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
  const _NameField({
    required this.skin,
    required this.controller,
    required this.onSubmit,
    this.autofocus = false,
    this.suffixIcon,
  });

  final Skin skin;
  final TextEditingController controller;
  final VoidCallback? onSubmit;
  final bool autofocus;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final ink = skin.windowInk;
    final style = TextStyle(fontFamily: skin.font, fontSize: 13, color: ink);
    final line = UnderlineInputBorder(
      borderSide: BorderSide(color: ink.withAlpha(120)),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      inputFormatters: [TextInputFormatter.withFunction(_fitName)],
      style: style,
      cursorColor: ink,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onSubmit?.call(),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Ваше имя',
        hintStyle: style.copyWith(color: ink.withAlpha(160)),
        enabledBorder: line,
        focusedBorder: line.copyWith(
          borderSide: BorderSide(color: ink, width: 2),
        ),
        suffixIcon: suffixIcon,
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

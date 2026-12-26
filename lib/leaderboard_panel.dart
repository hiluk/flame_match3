import 'package:flame/flame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'leaderboard_api.dart';
import 'leaderboard_cubit.dart';
import 'skin.dart';

/// Окно таблицы лидеров. Нарисовано виджетами, а не в сцене: здесь нужны
/// ввод имени и прокрутка. Размеры те же, что у сцены, 400×700.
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
              onTap: onClose,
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
                      child: IgnorePointer(
                        child: RawImage(
                          image: Flame.images.fromCache(
                            '${skin.name}/window.webp',
                          ),
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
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
                          child:
                              BlocBuilder<LeaderboardCubit, LeaderboardState>(
                                bloc: cubit,
                                builder: (context, state) => Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _header(),
                                    _NameField(
                                      // После сохранения поле строится заново.
                                      key: ValueKey(state.name),
                                      skin: skin,
                                      name: state.name,
                                      hasUnsent: state.hasUnsent,
                                      onSubmit: cubit.rename,
                                    ),
                                    const SizedBox(height: 8),
                                    Expanded(child: _table(state)),
                                  ],
                                ),
                              ),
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

class _NameField extends StatefulWidget {
  const _NameField({
    super.key,
    required this.skin,
    required this.name,
    required this.hasUnsent,
    required this.onSubmit,
  });

  final Skin skin;
  final String? name;
  final bool hasUnsent;
  final void Function(String name) onSubmit;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.skin.windowInk;
    final style = TextStyle(
      fontFamily: widget.skin.font,
      fontSize: 13,
      color: ink,
    );
    final line = UnderlineInputBorder(
      borderSide: BorderSide(color: ink.withAlpha(120)),
    );
    return TextField(
      controller: _controller,
      maxLength: maxNameLength,
      style: style,
      cursorColor: ink,
      textInputAction: TextInputAction.done,
      onSubmitted: widget.onSubmit,
      decoration: InputDecoration(
        isDense: true,
        counterText: '',
        hintText: widget.hasUnsent ? 'Имя для результата' : 'Имя в таблице',
        hintStyle: style.copyWith(color: ink.withAlpha(160)),
        enabledBorder: line,
        focusedBorder: line.copyWith(
          borderSide: BorderSide(color: ink, width: 2),
        ),
        suffixIcon: IconButton(
          tooltip: 'Сохранить имя',
          onPressed: () => widget.onSubmit(_controller.text),
          icon: Icon(Icons.check, color: ink),
        ),
      ),
    );
  }
}

/// Слово «ход» в нужной форме. Ходов в партии не больше двадцати.
String movesText(int count) => switch (count) {
  1 => '1 ход',
  2 || 3 || 4 => '$count хода',
  _ => '$count ходов',
};

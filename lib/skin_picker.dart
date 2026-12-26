import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart';

import 'art.dart';
import 'end_panel.dart';
import 'package:match3_rules/match3_rules.dart';
import 'skin.dart';
import 'skin_cubit.dart';

/// Кнопка под полем: фишка нынешнего стиля и подпись.
class SkinButton extends PositionComponent with TapCallbacks {
  SkinButton(this.skin, {required this.onPressed})
    : super(position: Vector2(18, 642), size: Vector2(110, 48));

  final Skin skin;
  final VoidCallback onPressed;

  @override
  Future<void> onLoad() => addAll([
    SpriteComponent(
      sprite: skin.gem(GemColor.purple),
      position: Vector2(20, 24),
      size: Vector2.all(50),
      anchor: Anchor.center,
      paint: smoothPaint(),
    ),
    Label(
      skin,
      'Стиль',
      Vector2(46, 24),
      fontSize: 13,
      anchor: Anchor.centerLeft,
    ),
  ]);

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

/// Окно выбора: закрытые стили видны силуэтами с условием.
class SkinPicker extends PositionComponent {
  SkinPicker(this.skin, this.progress, {required this.onSelect})
    : super(size: Vector2(400, 700), priority: 20);

  final Skin skin;
  final SkinState progress;
  final void Function(Skin skin) onSelect;

  @override
  Future<void> onLoad() async {
    await Future.wait([for (final option in Skin.values) option.loadGems()]);
    await addAll([
      _Shade(skin, onPressed: removeFromParent),
      window(skin),
      // Касания внутри окна его не закрывают.
      _Shield(),
      Label(
        skin,
        'Стиль',
        Vector2(64, 222),
        fontSize: 18,
        color: skin.windowInk,
        bold: true,
        anchor: Anchor.centerLeft,
      ),
      TextLink(
        Label(skin, '×', Vector2.zero(), fontSize: 24, color: skin.windowInk),
        center: Vector2(330, 222),
        size: Vector2.all(48),
        onPressed: removeFromParent,
      ),
      for (final (i, option) in Skin.values.indexed)
        _Option(
          skin,
          option,
          progress,
          position: Vector2(52, 246 + 64.0 * i),
          onPressed: () {
            if (!progress.isOpen(option)) return;
            removeFromParent();
            onSelect(option);
          },
        ),
    ]);
  }
}

/// Затемнение, которое не пропускает касания и свайпы к полю.
class _Shade extends Veil with TapCallbacks, DragCallbacks {
  _Shade(super.skin, {required this.onPressed});

  final VoidCallback onPressed;

  @override
  void onTapUp(TapUpEvent event) => onPressed();
}

class _Shield extends PositionComponent with TapCallbacks, DragCallbacks {
  _Shield() : super(position: Vector2(40, 190), size: Vector2(320, 330));
}

class _Option extends PositionComponent with TapCallbacks {
  _Option(
    this.skin,
    this.option,
    this.progress, {
    required super.position,
    required this.onPressed,
  }) : super(size: Vector2(296, 64));

  final Skin skin, option;
  final SkinState progress;
  final VoidCallback onPressed;

  bool get _isSelected => progress.skin == option;

  @override
  Future<void> onLoad() {
    final open = progress.isOpen(option);
    return addAll([
      for (final (i, color) in const [
        GemColor.red,
        GemColor.green,
        GemColor.purple,
      ].indexed)
        SpriteComponent(
          sprite: option.gem(color),
          position: Vector2(28 + 34.0 * i, 32),
          size: Vector2.all(42),
          anchor: Anchor.center,
          paint: smoothPaint()
            ..colorFilter = open
                ? null
                : ColorFilter.mode(
                    skin.windowInk.withAlpha(70),
                    BlendMode.srcIn,
                  ),
        ),
      Label(
        skin,
        option.title,
        Vector2(126, 23),
        fontSize: 14,
        color: skin.windowInk,
        bold: true,
        anchor: Anchor.centerLeft,
      ),
      Label(
        skin,
        _isSelected
            ? 'Выбран'
            : open
            ? 'Открыт'
            : 'Ещё ${winsText(option.wins - progress.wins)}',
        Vector2(126, 43),
        color: skin.windowInk,
        anchor: Anchor.centerLeft,
      ),
    ]);
  }

  @override
  void onTapUp(TapUpEvent event) => onPressed();

  @override
  void render(Canvas canvas) {
    if (!_isSelected) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), const Radius.circular(18)),
      Paint()..color = skin.windowInk.withAlpha(28),
    );
  }
}

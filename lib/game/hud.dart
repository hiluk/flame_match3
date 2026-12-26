import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:flutter/material.dart' hide Image;

import '../skins/skin.dart';
import '../ui/art.dart';
import 'game_bloc.dart';

/// Надпись, которая следит за состоянием партии.
class HudText extends TextComponent
    with FlameBlocListenable<GameBloc, GameState> {
  HudText({
    required this.label,
    required super.position,
    required super.textRenderer,
    required super.anchor,
  });

  final String Function(GameState state) label;

  @override
  void onInitialState(GameState state) => text = label(state);

  @override
  void onNewState(GameState state) => text = label(state);
}

/// Полоса, которая плавно догоняет состояние партии.
class FillBar extends PositionComponent
    with FlameBlocReader<GameBloc, GameState> {
  FillBar(
    Skin skin,
    String name, {
    required super.position,
    required super.size,
    required this.value,
  }) : _sprite = skin.sprite(name);

  final double Function(GameState state) value;
  final Sprite _sprite;
  double _shown = 0;

  @override
  void update(double dt) {
    final target = min(1.0, value(bloc.state));
    _shown += (target - _shown) * min(1, dt * 10);
  }

  @override
  void render(Canvas canvas) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width * _shown, height),
        Radius.circular(height / 2),
      ),
    );
    _sprite.render(canvas, size: size);
  }
}

class SoundButton extends PositionComponent
    with TapCallbacks, FlameBlocReader<GameBloc, GameState> {
  SoundButton(Skin skin)
    : _on = skin.sprite('sound_on'),
      _off = skin.sprite('sound_off'),
      super(position: Vector2(334, 642), size: Vector2.all(48));

  final Sprite _on, _off;

  @override
  void onTapDown(TapDownEvent event) => bloc.add(const SoundToggled());

  @override
  void render(Canvas canvas) => (bloc.state.muted ? _off : _on).render(
    canvas,
    // Поля картинки заняты тенью.
    position: Vector2.all(-16),
    size: Vector2.all(80),
    overridePaint: smoothPaint(),
  );
}

/// Множитель звена, появляется под полем.
class MultiplierBadge extends Picture {
  MultiplierBadge(Skin skin, int multiplier)
    : super(
        skin,
        'chain_x$multiplier',
        position: Vector2(162, 658),
        size: Vector2(150, 90),
        anchor: Anchor.center,
      ) {
    scale = Vector2.zero();
    addAll([
      popIn(),
      ScaleEffect.to(
        Vector2.zero(),
        EffectController(duration: 0.15, startDelay: 0.75),
      ),
      RemoveEffect(delay: 0.9),
    ]);
  }
}

import 'package:flutter/material.dart';

import 'theme.dart';

/// Фон во весь экран: ровный голубой лист с едва заметными сгибами.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Palette.background,
    child: SizedBox.expand(
      child: Image(
        image: AssetImage('assets/images/background.webp'),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    ),
  );
}

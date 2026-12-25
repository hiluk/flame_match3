import 'dart:math';

import 'package:flame/game.dart';
import 'package:flame_match3/match3.dart';
import 'package:flame_match3/match3_game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('партию свайпами можно доиграть, фишки стоят по местам', (
    tester,
  ) async {
    // Размер сцены, чтобы координаты экрана совпали с координатами игры.
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = Match3Game(rng: Random(3));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();

    Offset center(Cell cell) =>
        Offset(18 + (cell.col + 0.5) * 52, 140 + (cell.row + 0.5) * 52);

    while (game.model.status == GameStatus.playing) {
      final movesBefore = game.model.movesLeft;
      final (a, b) = validMoves(game.model.grid).first;
      await tester.dragFrom(center(a), center(b) - center(a));
      expect(game.model.movesLeft, movesBefore - 1);
      for (var frame = 0; game.isAnimating; frame++) {
        expect(frame, lessThan(3000), reason: 'анимация зависла');
        await tester.pump(const Duration(milliseconds: 16));
      }
      final views = game.board.descendants().whereType<GemView>().toList();
      expect(views, hasLength(49));
      for (final view in views) {
        final row = view.position.y ~/ 52, col = view.position.x ~/ 52;
        expect(game.model.grid[row][col], same(view.gem));
      }
    }

    await tester.pump();
    await tester.pump();
    await tester.tapAt(const Offset(200, 350));
    // Дольше таймера, которым Flutter отличает касание от жеста.
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.model.status, GameStatus.playing);
    expect(game.model.movesLeft, movesPerGame);
  });
}

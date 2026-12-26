/// Математика слота. Считается по лентам точно, без случайных чисел.
library;

import 'slot_rules.dart';

typedef SlotMath = ({
  /// Доля ставки, которую возвращают линии оплаченного вращения.
  double baseRtp,

  /// Доля ставки, которую возвращают бесплатные вращения.
  double freeSpinsRtp,

  /// Вероятность запустить бесплатные вращения.
  double freeSpinsChance,
});

/// Барабаны независимы, и каждая остановка равновероятна. Поэтому на любой
/// линии символы распределены одинаково, и достаточно посчитать одну.
SlotMath slotMath() {
  double share(int reel, bool Function(Symbol) test) =>
      reels[reel].where(test).length / reels[reel].length;

  var line = 0.0;
  for (final symbol in paytable.keys) {
    var run = share(0, (other) => other == symbol);
    for (var count = 1; count <= reels.length; count++) {
      final next = count == reels.length
          ? 0.0
          : share(count, (other) => other == symbol || other == Symbol.wild);
      line += run * (1 - next) * linePay(symbol, count);
      run *= next;
    }
  }

  // chances[n] — вероятность увидеть ровно n символов scatter.
  var chances = [1.0];
  for (var reel = 0; reel < reels.length; reel++) {
    final seen = rowCount * share(reel, (symbol) => symbol == Symbol.scatter);
    chances = [
      for (var n = 0; n <= chances.length; n++)
        (n < chances.length ? chances[n] * (1 - seen) : 0) +
            (n > 0 ? chances[n - 1] * seen : 0),
    ];
  }
  final chance = chances
      .skip(scattersForFreeSpins)
      .fold(0.0, (sum, value) => sum + value);

  return (
    baseRtp: line,
    freeSpinsRtp: chance * freeSpinCount * freeSpinMultiplier * line,
    freeSpinsChance: chance,
  );
}

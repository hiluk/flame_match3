/// Математика слота. Считается по лентам точно, без случайных чисел.
library;

import 'slot_rules.dart';

typedef SlotMath = ({
  /// Доля ставки, которую возвращают линии оплаченного вращения.
  double baseRtp,

  /// Доля ставки, которую возвращают бесплатные вращения.
  double freeSpinsRtp,

  double freeSpinsChance,
});

SlotMath slotMath() {
  final line = _lineRtp();
  final chance = _freeSpinsChance();
  return (
    baseRtp: line,
    freeSpinsRtp: chance * freeSpinCount * freeSpinMultiplier * line,
    freeSpinsChance: chance,
  );
}

double _share(int reel, bool Function(Symbol) test) =>
    reels[reel].where(test).length / reels[reel].length;

double _lineRtp() {
  var rtp = 0.0;
  for (final symbol in paytable.keys) {
    var run = _share(0, (other) => other == symbol);
    for (var count = 1; count <= reels.length; count++) {
      final next = count == reels.length
          ? 0.0
          : _share(count, (other) => other == symbol || other == Symbol.wild);
      rtp += run * (1 - next) * linePay(symbol, count);
      run *= next;
    }
  }
  return rtp;
}

double _freeSpinsChance() {
  var byScatterCount = [1.0];
  for (var reel = 0; reel < reels.length; reel++) {
    final inWindow =
        rowCount * _share(reel, (symbol) => symbol == Symbol.scatter);
    byScatterCount = [
      for (var n = 0; n <= byScatterCount.length; n++)
        (n < byScatterCount.length ? byScatterCount[n] * (1 - inWindow) : 0) +
            (n > 0 ? byScatterCount[n - 1] * inWindow : 0),
    ];
  }
  return byScatterCount
      .skip(scattersForFreeSpins)
      .fold(0.0, (sum, value) => sum + value);
}

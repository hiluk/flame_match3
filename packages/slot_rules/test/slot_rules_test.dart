import 'dart:math';

import 'package:slot_rules/slot_math.dart';
import 'package:slot_rules/slot_rules.dart';
import 'package:test/test.dart';

const c = Symbol.cherry, l = Symbol.lemon, p = Symbol.plum, s = Symbol.seven;
const w = Symbol.wild, f = Symbol.scatter;

/// Окно записано строками, как его видит игрок.
Spin spin(List<List<Symbol>> rows) => Spin([
  for (var reel = 0; reel < reels.length; reel++)
    [for (final row in rows) row[reel]],
]);

void main() {
  test('ленты держат правила, на которые опирается расчёт', () {
    expect(reels, hasLength(5));
    expect(reels.first, isNot(contains(w)));
    expect(reels.last, isNot(contains(w)));
    for (final reel in reels) {
      for (var stop = 0; stop < reel.length; stop++) {
        final seen = windowAt(reel, stop).where((symbol) => symbol == f);
        expect(seen.length, lessThanOrEqualTo(1));
      }
    }
    expect(paylines.map((line) => line.join()).toSet(), hasLength(10));
  });

  test('линия платит слева направо, wild заменяет символ', () {
    final result = spin([
      [l, p, l, p, l],
      [s, w, s, s, c],
      [p, c, p, c, p],
    ]);
    expect(result.wins, [(line: 0, symbol: s, count: 4, coins: 200)]);
    expect(result.coins, 200);
  });

  test('разрыв линии и две одинаковые не платят', () {
    final result = spin([
      [l, p, c, p, l],
      [s, s, c, s, s],
      [p, c, l, c, p],
    ]);
    expect(result.wins, isEmpty);
  });

  test('scatter считается по всему окну и не продолжает линию', () {
    final result = spin([
      [f, p, l, p, f],
      [s, s, f, s, s],
      [p, c, p, c, p],
    ]);
    expect(result.scatters, 3);
    expect(result.startsFreeSpins, isTrue);
    expect(result.wins, isEmpty);
  });

  test('раунд повторяется по зерну, бесплатные вращения удваивают', () {
    var withFreeSpins = 0;
    for (var seed = 0; seed < 300; seed++) {
      final round = Round.play(Random(seed));
      expect(Round.play(Random(seed)).coins, round.coins);
      final free = round.freeSpins;
      expect(free, hasLength(round.base.startsFreeSpins ? 10 : 0));
      expect(
        round.coins,
        round.base.coins + 2 * free.fold(0, (sum, spin) => sum + spin.coins),
      );
      if (free.isNotEmpty) withFreeSpins++;
    }
    expect(withFreeSpins, greaterThan(0));
  });

  test('формула совпадает с перебором всех сочетаний на линии', () {
    // Все 32⁵ остановок долго перебирать, поэтому одинаковые символы сложены.
    var total = 0.0;
    void walk(List<Symbol> line, double chance) {
      if (line.length == reels.length) {
        final window = [
          for (final symbol in line) [f, symbol, f],
        ];
        final win = Spin(window).wins.where((win) => win.line == 0);
        if (win.isNotEmpty) total += chance * win.single.coins;
        return;
      }
      final reel = reels[line.length];
      for (final symbol in reel.toSet()) {
        final count = reel.where((other) => other == symbol).length;
        walk([...line, symbol], chance * count / reel.length);
      }
    }

    walk([], 1);
    expect(slotMath().baseRtp, closeTo(total, 1e-12));
  });

  test('RTP равен 95,72 % и сходится с симуляцией', () {
    final (:baseRtp, :freeSpinsRtp, :freeSpinsChance) = slotMath();
    final rtp = baseRtp + freeSpinsRtp;
    expect(rtp, closeTo(0.9572, 0.00005));

    const rounds = 200000;
    final rng = Random(7);
    var sum = 0.0, squares = 0.0;
    var triggered = 0;
    for (var i = 0; i < rounds; i++) {
      final round = Round.play(rng);
      final payout = round.coins / totalBet;
      sum += payout;
      squares += payout * payout;
      if (round.freeSpins.isNotEmpty) triggered++;
    }
    final mean = sum / rounds;
    final error = sqrt((squares / rounds - mean * mean) / rounds);
    expect((mean - rtp).abs(), lessThan(4 * error));
    expect(triggered / rounds, closeTo(freeSpinsChance, 0.003));
  });
}

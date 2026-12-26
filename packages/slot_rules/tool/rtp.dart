// Сверяет точный RTP с симуляцией: dart run tool/rtp.dart [раундов] [зерно]
// ignore_for_file: avoid_print
import 'dart:math';

import 'package:slot_rules/slot_math.dart';
import 'package:slot_rules/slot_rules.dart';

void main(List<String> args) {
  final rounds = args.isEmpty ? 2000000 : int.parse(args.first);
  final rng = Random(args.length < 2 ? 1 : int.parse(args[1]));
  var sum = 0.0, squares = 0.0, best = 0.0;
  var winning = 0, triggered = 0;
  for (var i = 0; i < rounds; i++) {
    final round = Round.play(rng);
    final payout = round.coins / totalBet;
    sum += payout;
    squares += payout * payout;
    best = max(best, payout);
    if (payout > 0) winning++;
    if (round.freeSpins.isNotEmpty) triggered++;
  }
  final mean = sum / rounds;
  final deviation = sqrt(squares / rounds - mean * mean);
  final margin = 1.96 * deviation / sqrt(rounds);
  String percent(double value) => '${(100 * value).toStringAsFixed(2)} %';

  final (:baseRtp, :freeSpinsRtp, :freeSpinsChance) = slotMath();
  print('Точный RTP: ${percent(baseRtp + freeSpinsRtp)}');
  print('  линии ${percent(baseRtp)}, бесплатные ${percent(freeSpinsRtp)}');
  print('  бесплатные вращения: ${percent(freeSpinsChance)} раундов');
  print('Симуляция, $rounds раундов: ${percent(mean)} ± ${percent(margin)}');
  print('  с выигрышем ${percent(winning / rounds)}');
  print('  бесплатные вращения ${percent(triggered / rounds)}');
  print('  стандартное отклонение ${deviation.toStringAsFixed(2)} ставки');
  print('  лучший раунд ${best.toStringAsFixed(1)} ставки');
}

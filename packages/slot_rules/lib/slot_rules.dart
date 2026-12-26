/// Правила слота: барабаны, линии, выплаты и бесплатные вращения.
library;

import 'dart:math';

const rowCount = 3;

/// Символы в порядке возрастания выплат. [wild] заменяет любой из них, кроме
/// [scatter], и сам не платит. [scatter] запускает бесплатные вращения.
enum Symbol { cherry, lemon, plum, bell, star, seven, wild, scatter }

const _letters = {
  'C': Symbol.cherry,
  'L': Symbol.lemon,
  'P': Symbol.plum,
  'B': Symbol.bell,
  'S': Symbol.star,
  '7': Symbol.seven,
  'W': Symbol.wild,
  'F': Symbol.scatter,
};

/// Ленты барабанов, замкнутые в кольцо. На первом и последнем нет [Symbol.wild],
/// поэтому линию всегда начинает обычный символ. Между двумя [Symbol.scatter]
/// не меньше двух других символов: в окно попадает только один.
final List<List<Symbol>> reels = [
  for (final strip in const [
    '7LSPCPC7LBSFLPFCSLPBCLCBCBLPLCPC',
    'LCWPSCLPCBPLCP7BLFCPBCP7LFSLBSLC',
    'FPSC7LBWPCBLCSLPCLFLCB7PLPSCPCBL',
    'FWCPCPLCSCLBPLPLB7CSBFL7CLPLPSCB',
    'LBLCBP7CBLFCB7PCLPSCLFSLCPCSLPCP',
  ])
    [for (final letter in strip.split('')) _letters[letter]!],
];

/// Линия — номер строки на каждом барабане.
const paylines = [
  [1, 1, 1, 1, 1],
  [0, 0, 0, 0, 0],
  [2, 2, 2, 2, 2],
  [0, 1, 2, 1, 0],
  [2, 1, 0, 1, 2],
  [0, 0, 1, 2, 2],
  [2, 2, 1, 0, 0],
  [1, 0, 0, 0, 1],
  [1, 2, 2, 2, 1],
  [1, 0, 1, 2, 1],
];

/// Выплаты за три, четыре и пять символов подряд слева, в ставках на линию.
const paytable = {
  Symbol.cherry: [4, 12, 40],
  Symbol.lemon: [5, 15, 50],
  Symbol.plum: [6, 20, 75],
  Symbol.bell: [10, 40, 150],
  Symbol.star: [20, 80, 300],
  Symbol.seven: [50, 200, 1000],
};

/// Ставка на вращение: по одной монете на линию.
final int totalBet = paylines.length;

const scattersForFreeSpins = 3;
const freeSpinCount = 10;

/// Во сколько раз больше платят бесплатные вращения.
const freeSpinMultiplier = 2;

typedef LineWin = ({int line, Symbol symbol, int count, int coins});

/// Остановившиеся барабаны: окно `[барабан][строка]` и то, что оно принесло.
class Spin {
  Spin(this.window)
    : wins = [
        for (final (line, rows) in paylines.indexed)
          ?_lineWin(line, [
            for (final (reel, row) in rows.indexed) window[reel][row],
          ]),
      ],
      scatters = window
          .expand((column) => column)
          .where((symbol) => symbol == Symbol.scatter)
          .length;

  /// Останавливает каждый барабан в случайном месте.
  factory Spin.random(Random rng) => Spin([
    for (final reel in reels) windowAt(reel, rng.nextInt(reel.length)),
  ]);

  final List<List<Symbol>> window;
  final List<LineWin> wins;
  final int scatters;

  int get coins => wins.fold(0, (sum, win) => sum + win.coins);

  bool get startsFreeSpins => scatters >= scattersForFreeSpins;
}

/// Символы, видимые на барабане, который остановился на [stop].
List<Symbol> windowAt(List<Symbol> reel, int stop) => [
  for (var row = 0; row < rowCount; row++) reel[(stop + row) % reel.length],
];

LineWin? _lineWin(int line, List<Symbol> symbols) {
  final symbol = symbols.first;
  final count = symbols
      .takeWhile((other) => other == symbol || other == Symbol.wild)
      .length;
  final coins = linePay(symbol, count);
  return coins == 0
      ? null
      : (line: line, symbol: symbol, count: count, coins: coins);
}

/// Выплата за [count] символов подряд, ноль, если их меньше трёх.
int linePay(Symbol symbol, int count) =>
    count < 3 ? 0 : paytable[symbol]?[count - 3] ?? 0;

/// Оплаченное вращение и бесплатные, если оно их запустило. Бесплатные новых
/// не запускают, поэтому раунд всегда конечен.
class Round {
  Round._(this.base, this.freeSpins);

  /// Раунд полностью задан зерном: его можно повторить и проверить на сервере.
  factory Round.play(Random rng) {
    final base = Spin.random(rng);
    return Round._(base, [
      if (base.startsFreeSpins)
        for (var i = 0; i < freeSpinCount; i++) Spin.random(rng),
    ]);
  }

  final Spin base;
  final List<Spin> freeSpins;

  int get coins =>
      base.coins +
      freeSpinMultiplier * freeSpins.fold(0, (sum, spin) => sum + spin.coins);
}

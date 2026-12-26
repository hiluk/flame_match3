import 'dart:math';

/// Версия правил. Увеличивается с каждым изменением, от которого записанная
/// партия переигрывается иначе: по ней сервер отличает старую партию от поддельной.
const rulesVersion = 1;

const boardSize = 7;

/// Ходы и цель партии на рекорд. У уровней они свои, см. [Level].
const movesPerGame = 20;
const goalScore = 4000;
const pointsPerGem = 10;

/// Потолок множителя каскада: без него одна длинная цепочка выигрывает партию.
const maxMultiplier = 3;

/// Сколько убранных фишек заполняют шкалу. Партия начинается не с нуля:
/// начатую шкалу охотнее доводят до конца.
const chargeGoal = 60;
const startCharge = 15;

enum GemColor { red, yellow, green, blue, purple }

/// Что фишка очищает, когда исчезает: строку, столбец или весь свой цвет.
enum Bonus { row, column, color }

/// Случайный эффект полной шкалы: взрыв 3×3, один цвет целиком
/// или превращение трёх фишек в бонусные.
enum ChargeEffect { blast, color, bonuses }

enum GameStatus { playing, won, lost }

typedef Cell = ({int row, int col});
typedef Move = (Cell, Cell);

/// Запись партии: по зерну и обменам её можно переиграть.
/// Обмены без совпадения сюда не входят.
typedef Replay = ({int seed, List<Move> moves});

/// Переигрывает партию и возвращает её счёт. Null, если запись неверна:
/// обмен недопустим, партия не закончена или обмены идут после её конца.
int? replayScore(Replay replay) {
  final game = Match3(Random(replay.seed));
  for (final (from, to) in replay.moves) {
    if (!_isOnBoard(from) || !_isOnBoard(to)) return null;
    if (game.swap(from, to).isEmpty) return null;
  }
  return game.status == GameStatus.playing ? null : game.score;
}

bool _isOnBoard(Cell cell) =>
    cell.row >= 0 &&
    cell.row < boardSize &&
    cell.col >= 0 &&
    cell.col < boardSize;

/// Условия партии: сколько дано ходов и чего за них добиться.
/// Для победы нужны все цели сразу.
class Level {
  const Level({
    required this.moves,
    this.score = 0,
    this.collect = const {},
    this.ice = const [],
    this.twoStars = 0,
    this.threeStars = 0,
  });

  /// Партия на рекорд: только её результат идёт в таблицу лидеров.
  static const record = Level(moves: movesPerGame, score: goalScore);

  final int moves;
  final int score;

  /// Сколько фишек каждого цвета собрать.
  final Map<GemColor, int> collect;

  /// Строки поля: цифра — сколько слоёв льда в клетке, точка — льда нет.
  final List<String> ice;

  /// Сколько ходов сберечь на две и на три звезды.
  final int twoStars, threeStars;

  /// Звёзды за победу с запасом [movesLeft] ходов.
  int stars(int movesLeft) => movesLeft >= threeStars
      ? 3
      : movesLeft >= twoStars
      ? 2
      : 1;

  Map<Cell, int> get _iceCells => {
    for (final (row, line) in ice.indexed)
      for (final (col, layers) in line.split('').indexed)
        (row: row, col: col): ?int.tryParse(layers),
  };
}

/// Сравнивается по ссылке: сцена узнаёт по ней, какая фишка куда упала.
class Gem {
  Gem(this.color, [this.bonus]);

  final GemColor color;
  final Bonus? bonus;
}

/// Сработавший бонус: где стоял, что очистил и какого он цвета.
typedef Shot = ({Cell cell, Bonus bonus, GemColor color});

/// Одно звено каскада: что исчезло, что появилось и поле после падения.
class CascadeStep {
  CascadeStep({
    required this.removed,
    required this.created,
    required this.grid,
    required this.chain,
    required this.score,
    required this.charge,
    this.toCollect = const {},
    this.ice = const {},
    this.effect,
    this.shots = const [],
    this.blast,
  });

  final List<Gem> removed;

  /// Бонусные фишки и клетки, где они возникли до падения.
  final Map<Gem, Cell> created;
  final List<List<Gem>> grid;

  /// Номер звена. Ноль, если фишки не убирались.
  final int chain;

  /// Во сколько раз звено умножило очки.
  int get multiplier => min(chain, maxMultiplier);

  /// Общий счёт после этого звена.
  final int score;

  /// Заряд шкалы после этого звена, может превышать [chargeGoal].
  final int charge;

  /// Сколько фишек каждого цвета осталось собрать после этого звена.
  final Map<GemColor, int> toCollect;

  /// Слои льда, оставшиеся после этого звена.
  final Map<Cell, int> ice;

  /// Эффект шкалы, вызвавший это звено.
  final ChargeEffect? effect;

  /// Бонусы, сработавшие в этом звене.
  final List<Shot> shots;

  /// Середина взрыва 3×3, если его вызвала шкала.
  final Cell? blast;
}

class Match3 {
  Match3(Random rng, [Level level = Level.record])
    : this._(_newGrid(rng), rng, level);

  /// Поле с заданной раскладкой.
  Match3.from(List<List<Gem>> grid, Random rng, [Level level = Level.record])
    : this._(
        [
          for (final row in grid) [...row],
        ],
        rng,
        level,
      );

  Match3._(this._grid, this._rng, this.level)
    : movesLeft = level.moves,
      _toCollect = {...level.collect},
      _ice = level._iceCells;

  final Level level;
  final Random _rng;
  List<List<Gem>> _grid;

  int score = 0;
  int movesLeft;
  int charge = startCharge;

  /// Достигнутые цели отсюда удаляются.
  final Map<GemColor, int> _toCollect;
  final Map<Cell, int> _ice;

  Map<GemColor, int> get toCollect => {..._toCollect};

  Map<Cell, int> get ice => {..._ice};

  List<List<Gem>> get grid => [
    for (final row in _grid) [...row],
  ];

  GameStatus get status {
    if (score >= level.score && _toCollect.isEmpty && _ice.isEmpty) {
      return GameStatus.won;
    }
    return movesLeft > 0 ? GameStatus.playing : GameStatus.lost;
  }

  /// Меняет соседние фишки. Пустой список — ход недопустим и не потрачен.
  List<CascadeStep> swap(Cell a, Cell b) {
    final distance = (a.row - b.row).abs() + (a.col - b.col).abs();
    if (status != GameStatus.playing || distance != 1) return const [];
    _exchange(_grid, a, b);
    final combo = _combo(a, b);
    if (combo.cells.isEmpty && findRuns(_grid).isEmpty) {
      _exchange(_grid, a, b);
      return const [];
    }
    movesLeft--;
    final steps = [
      _clear(
        findRuns(_grid),
        chain: 1,
        swapped: {a, b},
        extra: combo.cells,
        spent: combo.cells.isEmpty ? const {} : {a, b},
        shots: combo.shots,
      ),
    ];
    var chain = 1;
    // Не больше одного эффекта за ход: лишний заряд ждёт следующего хода,
    // иначе эффекты подпитывают сами себя.
    var discharged = false;
    while (true) {
      final runs = findRuns(_grid);
      if (runs.isNotEmpty) {
        steps.add(_clear(runs, chain: ++chain));
      } else if (charge >= chargeGoal && !discharged) {
        discharged = true;
        charge -= chargeGoal;
        final effect =
            ChargeEffect.values[_rng.nextInt(ChargeEffect.values.length)];
        final step = _discharge(effect, chain: chain + 1);
        chain = max(chain, step.chain);
        steps.add(step);
      } else {
        break;
      }
    }
    if (shuffleIfStuck() case final shuffle?) steps.add(shuffle);
    return steps;
  }

  /// Перемешивает поле, если на нём не осталось ходов.
  CascadeStep? shuffleIfStuck() {
    if (validMoves(_grid).isNotEmpty) return null;
    final gems = [for (final row in _grid) ...row];
    var removed = const <Gem>[];
    for (var attempt = 0; !_isPlayable(_grid); attempt++) {
      if (attempt == 100) {
        // Из этих фишек поле не складывается: раздаём новые.
        removed = gems;
        _grid = _newGrid(_rng);
        break;
      }
      gems.shuffle(_rng);
      _grid = [
        for (var row = 0; row < boardSize; row++)
          gems.sublist(row * boardSize, (row + 1) * boardSize),
      ];
    }
    return CascadeStep(
      removed: removed,
      created: const {},
      grid: grid,
      chain: 0,
      score: score,
      charge: charge,
      toCollect: toCollect,
      ice: ice,
    );
  }

  /// Клетки, которые очищает обмен бонусных фишек, уже стоящих на новых местах,
  /// и бонусы, которые для этого срабатывают. Пусто, если комбинации нет.
  ({Set<Cell> cells, List<Shot> shots}) _combo(Cell a, Cell b) {
    final first = _at(a), second = _at(b);
    if (!isCombo(first, second)) return (cells: const {}, shots: const []);
    final bombs = [
      for (final cell in [a, b])
        if (_at(cell).bonus == Bonus.color) _shot(cell, Bonus.color),
    ];
    if (bombs.length == 2) {
      return (cells: {for (final cell in _cells) cell}, shots: bombs);
    }
    if (bombs.isEmpty) {
      return (
        cells: {..._row(b.row), ..._column(b.col)},
        shots: [_shot(b, Bonus.row), _shot(b, Bonus.column)],
      );
    }
    // Бомба убирает цвет соседа, а его линия повторяется в каждой такой фишке.
    final other = first.bonus == Bonus.color ? second : first;
    final targets = _ofColor(other.color).toList();
    return (
      cells: {
        a,
        b,
        for (final cell in targets) ...[
          cell,
          if (other.bonus == Bonus.row) ..._row(cell.row),
          if (other.bonus == Bonus.column) ..._column(cell.col),
        ],
      },
      shots: [
        ...bombs,
        if (other.bonus case final line?)
          for (final cell in targets) _shot(cell, line),
      ],
    );
  }

  Shot _shot(Cell cell, Bonus bonus) =>
      (cell: cell, bonus: bonus, color: _at(cell).color);

  CascadeStep _discharge(ChargeEffect effect, {required int chain}) {
    switch (effect) {
      case ChargeEffect.blast:
        final row = 1 + _rng.nextInt(boardSize - 2);
        final col = 1 + _rng.nextInt(boardSize - 2);
        return _clear(
          const [],
          chain: chain,
          effect: effect,
          blast: (row: row, col: col),
          extra: {
            for (var i = -1; i <= 1; i++)
              for (var j = -1; j <= 1; j++) (row: row + i, col: col + j),
          },
        );
      case ChargeEffect.color:
        final target = _cells.elementAt(_rng.nextInt(boardSize * boardSize));
        return _clear(
          const [],
          chain: chain,
          effect: effect,
          extra: _ofColor(_at(target).color).toSet(),
        );
      case ChargeEffect.bonuses:
        final plain = [
          for (final cell in _cells)
            if (_at(cell).bonus == null) cell,
        ]..shuffle(_rng);
        final removed = <Gem>[];
        final created = <Gem, Cell>{};
        for (final cell in plain.take(3)) {
          final old = _at(cell);
          final gem = Gem(
            old.color,
            _rng.nextBool() ? Bonus.row : Bonus.column,
          );
          removed.add(old);
          created[gem] = cell;
          _grid[cell.row][cell.col] = gem;
        }
        return CascadeStep(
          removed: removed,
          created: created,
          grid: grid,
          chain: 0,
          score: score,
          charge: charge,
          toCollect: toCollect,
          ice: ice,
          effect: effect,
        );
    }
  }

  /// Убирает ряды [runs] и клетки [extra]. Бонусы в клетках [spent] уже
  /// сработали в комбинации [shots] и второй раз не запускаются.
  CascadeStep _clear(
    List<List<Cell>> runs, {
    required int chain,
    Set<Cell> swapped = const {},
    Set<Cell> extra = const {},
    Set<Cell> spent = const {},
    List<Shot> shots = const [],
    ChargeEffect? effect,
    Cell? blast,
  }) {
    final created = <Gem, Cell>{};
    for (final run in runs.where((run) => run.length >= 4)) {
      final cell = run.firstWhere(
        swapped.contains,
        orElse: () => run[run.length ~/ 2],
      );
      // Два ряда могут пересечься в этой клетке, а фишка в ней одна.
      if (created.containsValue(cell)) continue;
      final bonus = run.length >= 5
          ? Bonus.color
          : run.first.row == run.last.row
          ? Bonus.row
          : Bonus.column;
      created[Gem(_at(cell).color, bonus)] = cell;
    }

    // Бонус может задеть другой бонус, поэтому обходим очередью.
    final cleared = <Cell>{};
    final fired = [...shots];
    final queue = [for (final run in runs) ...run, ...extra];
    while (queue.isNotEmpty) {
      final cell = queue.removeLast();
      if (!cleared.add(cell) || spent.contains(cell)) continue;
      final bonus = _at(cell).bonus;
      if (bonus != null) fired.add(_shot(cell, bonus));
      switch (bonus) {
        case Bonus.row:
          queue.addAll(_row(cell.row));
        case Bonus.column:
          queue.addAll(_column(cell.col));
        case Bonus.color:
          queue.addAll(_ofColor(_at(cell).color));
        case null:
      }
    }

    final removed = [for (final cell in cleared) _at(cell)];
    score += cleared.length * pointsPerGem * min(chain, maxMultiplier);
    charge += cleared.length;
    for (final cell in cleared) {
      _countDown(_toCollect, _at(cell).color);
      _countDown(_ice, cell);
    }
    _drop(cleared, created);
    return CascadeStep(
      removed: removed,
      created: created,
      grid: grid,
      chain: chain,
      score: score,
      charge: charge,
      toCollect: toCollect,
      ice: ice,
      effect: effect,
      shots: fired,
      blast: blast,
    );
  }

  /// Роняет фишки в освободившиеся клетки и досыпает новые сверху.
  void _drop(Set<Cell> cleared, Map<Gem, Cell> created) {
    final placed = {
      for (final MapEntry(:key, :value) in created.entries) value: key,
    };
    for (var col = 0; col < boardSize; col++) {
      final column = <Gem>[];
      for (var row = 0; row < boardSize; row++) {
        final cell = (row: row, col: col);
        final gem = placed[cell] ?? (cleared.contains(cell) ? null : _at(cell));
        if (gem != null) column.add(gem);
      }
      final missing = boardSize - column.length;
      for (var row = 0; row < boardSize; row++) {
        _grid[row][col] = row < missing
            ? _randomGem(_rng)
            : column[row - missing];
      }
    }
  }

  Gem _at(Cell cell) => _grid[cell.row][cell.col];

  Iterable<Cell> _ofColor(GemColor color) =>
      _cells.where((cell) => _at(cell).color == color);
}

void _countDown<K>(Map<K, int> left, K key) {
  final count = left[key];
  if (count == null) return;
  if (count == 1) {
    left.remove(key);
  } else {
    left[key] = count - 1;
  }
}

Iterable<Cell> get _cells sync* {
  for (var row = 0; row < boardSize; row++) {
    yield* _row(row);
  }
}

Iterable<Cell> _row(int row) =>
    Iterable.generate(boardSize, (col) => (row: row, col: col));

Iterable<Cell> _column(int col) =>
    Iterable.generate(boardSize, (row) => (row: row, col: col));

/// Срабатывает ли обмен сам по себе, без ряда: два бонуса
/// или цветная бомба с любой фишкой.
bool isCombo(Gem a, Gem b) =>
    a.bonus == Bonus.color ||
    b.bonus == Bonus.color ||
    (a.bonus != null && b.bonus != null);

/// Все ряды из трёх и более фишек одного цвета.
List<List<Cell>> findRuns(List<List<Gem>> grid) {
  final runs = <List<Cell>>[];
  for (final horizontal in [true, false]) {
    for (var line = 0; line < boardSize; line++) {
      var run = <Cell>[];
      for (var i = 0; i < boardSize; i++) {
        final cell = horizontal ? (row: line, col: i) : (row: i, col: line);
        final continues =
            run.isNotEmpty &&
            grid[run.last.row][run.last.col].color ==
                grid[cell.row][cell.col].color;
        if (!continues) {
          if (run.length >= 3) runs.add(run);
          run = [];
        }
        run.add(cell);
      }
      if (run.length >= 3) runs.add(run);
    }
  }
  return runs;
}

/// Все обмены, после которых что-нибудь совпадёт или сработает.
/// На поле не должно быть готовых рядов: проверяются только сдвинутые фишки.
List<Move> validMoves(List<List<Gem>> grid) {
  final copy = [
    for (final row in grid) [...row],
  ];
  final moves = <Move>[];
  for (var row = 0; row < boardSize; row++) {
    for (var col = 0; col < boardSize; col++) {
      final cell = (row: row, col: col);
      for (final next in [(row: row, col: col + 1), (row: row + 1, col: col)]) {
        if (next.row == boardSize || next.col == boardSize) continue;
        final combo = isCombo(
          copy[cell.row][cell.col],
          copy[next.row][next.col],
        );
        _exchange(copy, cell, next);
        if (combo || _inRun(copy, cell) || _inRun(copy, next)) {
          moves.add((cell, next));
        }
        _exchange(copy, cell, next);
      }
    }
  }
  return moves;
}

bool _inRun(List<List<Gem>> grid, Cell cell) {
  final color = grid[cell.row][cell.col].color;
  int same(int rowStep, int colStep) {
    var count = 0;
    var row = cell.row + rowStep, col = cell.col + colStep;
    while (row >= 0 &&
        row < boardSize &&
        col >= 0 &&
        col < boardSize &&
        grid[row][col].color == color) {
      count++;
      row += rowStep;
      col += colStep;
    }
    return count;
  }

  return same(0, -1) + same(0, 1) >= 2 || same(-1, 0) + same(1, 0) >= 2;
}

bool _isPlayable(List<List<Gem>> grid) =>
    findRuns(grid).isEmpty && validMoves(grid).isNotEmpty;

void _exchange(List<List<Gem>> grid, Cell a, Cell b) {
  final gem = grid[a.row][a.col];
  grid[a.row][a.col] = grid[b.row][b.col];
  grid[b.row][b.col] = gem;
}

Gem _randomGem(Random rng) =>
    Gem(GemColor.values[rng.nextInt(GemColor.values.length)]);

List<List<Gem>> _newGrid(Random rng) {
  while (true) {
    final grid = <List<Gem>>[];
    for (var row = 0; row < boardSize; row++) {
      final line = <Gem>[];
      grid.add(line);
      for (var col = 0; col < boardSize; col++) {
        Gem gem;
        do {
          gem = _randomGem(rng);
        } while ((col >= 2 &&
                line[col - 1].color == gem.color &&
                line[col - 2].color == gem.color) ||
            (row >= 2 &&
                grid[row - 1][col].color == gem.color &&
                grid[row - 2][col].color == gem.color));
        line.add(gem);
      }
    }
    if (validMoves(grid).isNotEmpty) return grid;
  }
}

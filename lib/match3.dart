import 'dart:math';

const boardSize = 7;
const movesPerGame = 20;
const goalScore = 2500;
const pointsPerGem = 10;

enum GemColor { red, yellow, green, blue, purple }

/// Какую линию фишка очищает, когда исчезает.
enum Bonus { row, column }

enum GameStatus { playing, won, lost }

typedef Cell = ({int row, int col});
typedef Move = (Cell, Cell);

/// Сравнивается по ссылке: сцена узнаёт по ней, какая фишка куда упала.
class Gem {
  Gem(this.color, [this.bonus]);

  final GemColor color;
  final Bonus? bonus;
}

/// Одно звено каскада: что исчезло, что появилось и поле после падения.
class CascadeStep {
  CascadeStep({
    required this.removed,
    required this.created,
    required this.grid,
    required this.chain,
    required this.score,
  });

  final List<Gem> removed;

  /// Бонусные фишки и клетки, где они возникли до падения.
  final Map<Gem, Cell> created;
  final List<List<Gem>> grid;

  /// Номер звена, он же множитель очков. Ноль у перемешивания.
  final int chain;

  /// Общий счёт после этого звена.
  final int score;
}

class Match3 {
  Match3(this._rng) : _grid = _newGrid(_rng);

  /// Поле с заданной раскладкой.
  Match3.from(List<List<Gem>> grid, this._rng)
    : _grid = [
        for (final row in grid) [...row],
      ];

  final Random _rng;
  List<List<Gem>> _grid;

  int score = 0;
  int movesLeft = movesPerGame;

  List<List<Gem>> get grid => [
    for (final row in _grid) [...row],
  ];

  GameStatus get status {
    if (score >= goalScore) return GameStatus.won;
    return movesLeft > 0 ? GameStatus.playing : GameStatus.lost;
  }

  /// Меняет соседние фишки. Пустой список — ход недопустим и не потрачен.
  List<CascadeStep> swap(Cell a, Cell b) {
    final distance = (a.row - b.row).abs() + (a.col - b.col).abs();
    if (status != GameStatus.playing || distance != 1) return const [];
    _exchange(_grid, a, b);
    var runs = findRuns(_grid);
    if (runs.isEmpty) {
      _exchange(_grid, a, b);
      return const [];
    }
    movesLeft--;
    final steps = <CascadeStep>[];
    while (runs.isNotEmpty) {
      steps.add(_clear(runs, chain: steps.length + 1, swapped: {a, b}));
      runs = findRuns(_grid);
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
    );
  }

  CascadeStep _clear(
    List<List<Cell>> runs, {
    required int chain,
    required Set<Cell> swapped,
  }) {
    final created = <Gem, Cell>{};
    for (final run in runs.where((run) => run.length >= 4)) {
      final cell = run.firstWhere(
        (cell) => chain == 1 && swapped.contains(cell),
        orElse: () => run[run.length ~/ 2],
      );
      final bonus = run.first.row == run.last.row ? Bonus.row : Bonus.column;
      created[Gem(_at(cell).color, bonus)] = cell;
    }

    // Бонус может задеть другой бонус, поэтому обходим очередью.
    final cleared = <Cell>{};
    final queue = [for (final run in runs) ...run];
    while (queue.isNotEmpty) {
      final cell = queue.removeLast();
      if (!cleared.add(cell)) continue;
      switch (_at(cell).bonus) {
        case Bonus.row:
          for (var i = 0; i < boardSize; i++) {
            queue.add((row: cell.row, col: i));
          }
        case Bonus.column:
          for (var i = 0; i < boardSize; i++) {
            queue.add((row: i, col: cell.col));
          }
        case null:
      }
    }

    final removed = [for (final cell in cleared) _at(cell)];
    score += cleared.length * pointsPerGem * chain;
    _drop(cleared, created);
    return CascadeStep(
      removed: removed,
      created: created,
      grid: grid,
      chain: chain,
      score: score,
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
}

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

/// Все обмены, после которых что-нибудь совпадёт.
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
        _exchange(copy, cell, next);
        if (findRuns(copy).isNotEmpty) moves.add((cell, next));
        _exchange(copy, cell, next);
      }
    }
  }
  return moves;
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

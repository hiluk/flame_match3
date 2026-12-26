import 'package:match3_rules/match3_rules.dart';
import 'package:sqlite3/sqlite3.dart';

typedef Entry = ({int rank, String name, int score, int moves, bool isYou});

/// Лучшая партия каждого игрока. Выше тот, кто выиграл за меньшее число ходов,
/// при равенстве — у кого больше очков. Проигравшие тратят все ходы, а очков
/// у них меньше цели, поэтому они всегда ниже победителей.
class Leaderboard {
  Leaderboard(this._db) {
    _db.execute('''
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS results (
        player TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        score INTEGER NOT NULL,
        moves INTEGER NOT NULL,
        seed INTEGER NOT NULL,
        played_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      ) STRICT;
      CREATE INDEX IF NOT EXISTS results_rank
        ON results (moves, score DESC, played_at, player);
    ''');
  }

  final Database _db;

  /// Сохраняет результат, если он лучше прежнего. Имя меняется в любом случае.
  /// Возвращает false, если партия не переигрывается.
  bool submit({
    required String player,
    required String name,
    required Replay replay,
  }) {
    final score = replayScore(replay);
    if (score == null) return false;
    _db.execute(
      '''
      INSERT INTO results (player, name, score, moves, seed)
      VALUES (?1, ?2, ?3, ?4, ?5)
      ON CONFLICT (player) DO UPDATE SET
        score = excluded.score, moves = excluded.moves,
        seed = excluded.seed, played_at = excluded.played_at
      WHERE (excluded.moves, -excluded.score) < (moves, -score)
      ''',
      [player, name, score, replay.moves.length, replay.seed],
    );
    _db.execute('UPDATE results SET name = ? WHERE player = ?', [name, player]);
    return true;
  }

  /// Первые [limit] мест и строка игрока [player], если он ниже.
  List<Entry> top({String? player, int limit = 10}) => [
    for (final row in _db.select(
      '''
      SELECT * FROM (
        SELECT player, name, score, moves, ROW_NUMBER() OVER (
          ORDER BY moves, score DESC, played_at, player
        ) AS rank FROM results
      ) WHERE rank <= ?1 OR player = ?2 ORDER BY rank
      ''',
      [limit, player],
    ))
      (
        rank: row['rank'] as int,
        name: row['name'] as String,
        score: row['score'] as int,
        moves: row['moves'] as int,
        isYou: row['player'] == player,
      ),
  ];
}

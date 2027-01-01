/// Договорённости игры и сервера о таблице лидеров: что считается именем,
/// как записана партия и какой результат выше.
library;

import 'match3_rules.dart';

/// Знаки считаются по кодам Unicode: флаг и эмодзи с оттенком кожи — это два.
const maxNameLength = 16;

/// Управляющие и невидимые символы: с ними имя ломает строку таблицы.
final _hidden = RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true);

String _visible(String raw) => raw.replaceAll(_hidden, '').trim();

bool isNameTooLong(String raw) => _visible(raw).runes.length > maxNameLength;

/// Имя в том виде, в каком оно попадёт в таблицу. Null, если оно пустое
/// или слишком длинное.
String? playerName(String raw) {
  final name = _visible(raw);
  return name.isEmpty || isNameTooLong(raw) ? null : name;
}

/// Законченная партия и её счёт.
typedef Result = ({Replay replay, int score});

/// Сначала меньше ходов, потом больше очков. Меньше нуля, если [a] выше [b].
int compareResults(Result a, Result b) {
  final byMoves = a.replay.moves.length.compareTo(b.replay.moves.length);
  return byMoves != 0 ? byMoves : b.score.compareTo(a.score);
}

/// Обмен записан как `[строка, столбец, строка, столбец]`.
Map<String, Object> replayToJson(Replay replay) => {
  'rules': rulesVersion,
  'seed': replay.seed,
  'moves': [
    for (final (from, to) in replay.moves) [from.row, from.col, to.row, to.col],
  ],
};

/// Сыграна ли партия по этим же правилам. До появления версии она была первой.
bool hasSameRules(Map<Object?, Object?> json) =>
    (json['rules'] ?? 1) == rulesVersion;

/// Null, если запись испорчена. Сами обмены проверяет [replayScore].
Replay? replayFromJson(Object? json) {
  if (json case {
    'seed': final int seed,
    'moves': final List<Object?> list,
  } when seed >= 0 && seed < 1 << 31 && list.length <= movesPerGame) {
    final moves = <Move>[
      for (final move in list)
        if (move case [
          final int row,
          final int col,
          final int toRow,
          final int toCol,
        ])
          ((row: row, col: col), (row: toRow, col: toCol)),
    ];
    if (moves.length == list.length) return (seed: seed, moves: moves);
  }
  return null;
}

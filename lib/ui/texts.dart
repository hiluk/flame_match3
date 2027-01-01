/// Слово «ход» в форме для числа [count].
String movesWord(int count) => switch ((count % 10, count % 100)) {
  (1, != 11) => 'ход',
  (2 || 3 || 4, < 12 || > 14) => 'хода',
  _ => 'ходов',
};

String movesText(int count) => '$count ${movesWord(count)}';

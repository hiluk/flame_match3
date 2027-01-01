import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Какие папки `lib` может подключать каждая папка, кроме самой себя.
const _allowedFolders = {
  'audio': <String>{},
  'storage': <String>{},
  'ui': {'skins'},
  'skins': {'storage', 'ui'},
  'levels': {'skins', 'ui'},
  'leaderboard': {'skins', 'storage', 'ui'},
  'game': {'leaderboard', 'levels', 'skins', 'storage', 'ui'},
};

/// Пакеты, о которых знает только одна папка.
const _packageOwners = {
  'shared_preferences': 'storage',
  'http': 'leaderboard',
  'flame_audio': 'audio',
  'web': 'audio',
};

typedef _Source = ({String path, String code});

/// Код без комментариев: в них запрещённое слово ничего не значит.
List<_Source> _sources(String folder) => [
  for (final file in Directory(folder).listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      (
        path: file.path.replaceAll(r'\', '/'),
        code: file.readAsStringSync().replaceAll(
          RegExp(r'^\s*//.*$', multiLine: true),
          '',
        ),
      ),
];

final _directive = RegExp('^(?:import|export) [^;]*;', multiLine: true);
final _scene = RegExp('^package:(flame|flutter)');
final _quoted = RegExp("'([^']+)'");

Iterable<String> _imports(_Source source) => _directive
    .allMatches(source.code)
    .expand((directive) => _quoted.allMatches(directive[0]!))
    .map((uri) => uri[1]!);

/// Папка внутри `lib` или null для `lib/main.dart`.
String? _folder(String path) {
  final parts = path.split('/');
  return parts.length > 2 ? parts[1] : null;
}

List<String> _uses(List<_Source> sources, RegExp pattern) => [
  for (final (:path, :code) in sources)
    for (final match in pattern.allMatches(code)) '$path: ${match[0]}',
];

void main() {
  final lib = _sources('lib');

  test('папки lib подключают только разрешённые папки', () {
    final violations = <String>[];
    for (final source in lib) {
      final from = _folder(source.path);
      if (from == null) continue;
      for (final uri in _imports(source)) {
        if (uri.contains(':')) continue;
        final to = _folder(Uri.parse(source.path).resolve(uri).path);
        if (to == from) continue;
        if (!(_allowedFolders[from]?.contains(to) ?? false)) {
          violations.add('${source.path}: $uri');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'Передайте нужное через конструктор в lib/main.dart или перенесите '
          'общий код. Новую папку впишите в _allowedFolders.',
    );
  });

  test('пакет подключает только та папка, которая за него отвечает', () {
    final violations = [
      for (final source in lib)
        for (final uri in _imports(source))
          if (Uri.parse(uri) case Uri(
            scheme: 'package',
            pathSegments: [final package, ...],
          ) when _packageOwners.containsKey(package))
            if (_folder(source.path) != _packageOwners[package])
              '${source.path}: $uri',
    ];
    expect(
      violations,
      isEmpty,
      reason: 'Используйте класс папки-владельца из _packageOwners.',
    );
  });

  test('состояние на Bloc не знает о Flame и виджетах', () {
    final violations = [
      for (final source in lib)
        if (source.path.endsWith('_bloc.dart') ||
            source.path.endsWith('_cubit.dart'))
          for (final uri in _imports(source))
            if (_scene.hasMatch(uri)) '${source.path}: $uri',
    ];
    expect(
      violations,
      isEmpty,
      reason: 'Анимации живут в сцене, она следит за состоянием сама.',
    );
  });

  test('игра не ждёт по таймеру', () {
    expect(
      _uses(lib, RegExp(r'\bTimer(\.periodic)?\(|\bFuture(<\w+>)?\.delayed\(')),
      isEmpty,
      reason:
          'Такая задержка не останавливается вместе с игрой и скрывает гонки. '
          'Дождитесь конца анимации или возьмите TimerComponent.',
    );
  });

  test('правила дают одинаковый результат в игре и на сервере', () {
    final rules = [
      ..._sources('packages/match3_rules/lib'),
      ..._sources('packages/slot_rules/lib'),
    ];
    expect(
      _uses(
        rules,
        RegExp(r"\bRandom(\(\)|\.secure\b)|\bDateTime\.now\b|'dart:(io|ui)'"),
      ),
      isEmpty,
      reason:
          'Сервер переигрывает партию по зерну. Случайность передавайте '
          'параметром, время и файлы оставьте вызывающему.',
    );
  });
}

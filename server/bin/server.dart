import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:match3_server/api.dart';
import 'package:match3_server/leaderboard.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

/// Настройки берутся из окружения: `DB_PATH`, `PORT` и `ALLOWED_ORIGINS`
/// через запятую. Наружу сервер не смотрит, перед ним стоит nginx.
Future<void> main() async {
  // На сервере нет пакета libsqlite3-dev, а с ним и имени без номера версии.
  open.overrideFor(
    OperatingSystem.linux,
    () => DynamicLibrary.open('libsqlite3.so.0'),
  );
  final env = Platform.environment;
  final db = sqlite3.open(env['DB_PATH'] ?? 'leaderboard.db');
  final api = Api(
    Leaderboard(db),
    allowedOrigins: {...?env['ALLOWED_ORIGINS']?.split(',')},
  );
  final server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    int.parse(env['PORT'] ?? '8081'),
  );
  stdout.writeln(
    'Таблица лидеров: http://${server.address.host}:${server.port}',
  );
  for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint]) {
    signal.watch().listen((_) async {
      await server.close();
      db.dispose();
      exit(0);
    });
  }
  server.listen((request) => unawaited(api.handle(request)));
}

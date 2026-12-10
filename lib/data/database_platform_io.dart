import 'dart:io' show Platform;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

bool _ffiInitialized = false;

/// Resolves the SQLite [DatabaseFactory] and database file path on native
/// platforms (Android, iOS, macOS, Windows, Linux).
Future<(DatabaseFactory, String)> resolvePlatformDatabase(
  String dbName, {
  String? customPath,
}) async {
  if (Platform.isWindows || Platform.isLinux) {
    if (!_ffiInitialized) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      _ffiInitialized = true;
    }
  }

  final dbDir = await getDatabasesPath();
  final fullPath = customPath ?? p.join(dbDir, dbName);
  return (databaseFactory, fullPath);
}

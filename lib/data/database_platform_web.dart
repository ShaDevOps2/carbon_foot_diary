import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Resolves the SQLite WebAssembly [DatabaseFactory] on Flutter Web
/// (Chrome, Edge, Firefox, Safari), persisting data in IndexedDB.
Future<(DatabaseFactory, String)> resolvePlatformDatabase(
  String dbName, {
  String? customPath,
}) async {
  return (databaseFactoryFfiWebNoWebWorker, customPath ?? dbName);
}

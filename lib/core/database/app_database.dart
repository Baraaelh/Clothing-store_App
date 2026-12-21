import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../sync/change_applier.dart';
import 'schema.dart';

/// نقطة الوصول الوحيدة لقاعدة SQLite المحلية.
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path}) : _factory = factory ?? databaseFactory, _path = path;

  static const int version = 3;
  static const String fileName = 'anaqa_mobile.db';

  final DatabaseFactory _factory;
  final String? _path;
  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final path = _path ?? p.join(await _factory.getDatabasesPath(), fileName);
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final statement in [...Schema.v2, ...Schema.v3]) {
            batch.execute(statement);
          }
          await batch.commit(noResult: true);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            // v1 كان قبل ربط الـ API الحقيقي (بيانات تجريبية فقط): نبدأ من جديد.
            final tables = await db.rawQuery(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
            );
            final batch = db.batch();
            for (final t in tables) {
              batch.execute('DROP TABLE IF EXISTS "${t['name']}"');
            }
            for (final statement in [...Schema.v2, ...Schema.v3]) {
              batch.execute(statement);
            }
            await batch.commit(noResult: true);
            return;
          }
          if (oldVersion < 3) {
            final batch = db.batch();
            for (final statement in Schema.v3) {
              batch.execute(statement);
            }
            await batch.commit(noResult: true);
            // الصور كانت تُحفظ في cache_other؛ انقلها للجدول الجديد.
            final rows = await db.query(Tables.other, where: 'entity = ?', whereArgs: ['images']);
            for (final r in rows) {
              final d = (jsonDecode(r['data']! as String) as Map).cast<String, Object?>();
              await db.insert(
                Tables.images,
                ChangeApplier.imageRow(r['id']! as int, d),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
            await db.delete(Tables.other, where: 'entity = ?', whereArgs: ['images']);
          }
          // ترحيلات الإصدارات القادمة: if (oldVersion < 4) { ... }
        },
      ),
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

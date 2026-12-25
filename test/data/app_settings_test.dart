import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/settings/data/app_settings_repository_impl.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('app_settings', () {
    late Directory dir;
    late Database db;
    late AppSettingsRepositoryImpl repo;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('wtnotes-settings');
      db = await AppDatabase.open(
        path: '${dir.path}/settings.db',
        factory: databaseFactoryFfi,
      );
      repo = AppSettingsRepositoryImpl(db: db);
    });

    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    test('未设置时提醒总开关默认为开', () async {
      final result = await repo.remindersEnabled();
      expect(
        result.fold(onSuccess: (v) => v, onFailure: (e) => throw e),
        isTrue,
      );
    });

    test('写入后可读回，重开数据库仍保持', () async {
      await repo.setRemindersEnabled(false);
      final result = await repo.remindersEnabled();
      expect(
        result.fold(onSuccess: (v) => v, onFailure: (e) => throw e),
        isFalse,
      );

      await db.close();
      db = await AppDatabase.open(
        path: '${dir.path}/settings.db',
        factory: databaseFactoryFfi,
      );
      final again = await AppSettingsRepositoryImpl(db: db).remindersEnabled();
      expect(
        again.fold(onSuccess: (v) => v, onFailure: (e) => throw e),
        isFalse,
      );
    });

    test('重复写入覆盖旧值', () async {
      await repo.setRemindersEnabled(false);
      await repo.setRemindersEnabled(true);
      final rows = await db.query('app_settings');
      expect(rows.length, 1);
      expect(rows.single['value'], 'true');
    });
  });

  group('schema 迁移', () {
    test('从 v1 升级到 v2 会补建 app_settings 且不丢数据', () async {
      final dir = await Directory.systemTemp.createTemp('wtnotes-migrate');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/legacy.db';

      // 手工构造一个 v1 库。
      final legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE todo_items (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                note TEXT,
                status INTEGER NOT NULL DEFAULT 0,
                due_date INTEGER,
                category_id TEXT,
                position INTEGER NOT NULL,
                completed_at INTEGER,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                deleted_at INTEGER
              )
            ''');
            await db.execute('''
              CREATE TABLE reminder_schedules (
                id TEXT PRIMARY KEY,
                time_of_day TEXT NOT NULL,
                enabled INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                deleted_at INTEGER
              )
            ''');
          },
        ),
      );
      await legacy.insert('todo_items', {
        'id': 'keep-me',
        'title': '迁移前的事项',
        'status': 0,
        'position': 1024,
        'created_at': 1,
        'updated_at': 1,
      });
      await legacy.close();

      final upgraded = await AppDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      addTearDown(() => upgraded.close());

      expect(await upgraded.getVersion(), AppDatabase.schemaVersion);
      final tables = await upgraded.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(tables.map((r) => r['name'] as String), contains('app_settings'));

      final rows = await upgraded.query('todo_items');
      expect(rows.single['id'], 'keep-me');
      expect(rows.single['title'], '迁移前的事项');
    });
  });
}

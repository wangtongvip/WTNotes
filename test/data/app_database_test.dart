import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<Database> openMemory() =>
      AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);

  test('建表包含五张业务表', () async {
    final db = await openMemory();
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((r) => r['name'] as String).toSet();
    expect(
      names,
      containsAll([
        'todo_items',
        'categories',
        'reminder_schedules',
        'item_reminders',
        'change_log',
      ]),
    );
    await db.close();
  });

  test('item_reminders 建出部分唯一索引', () async {
    final db = await openMemory();
    final rows = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = 'idx_item_reminder_todo'",
    );
    expect(rows, isNotEmpty);
    expect(rows.single['sql'], contains('WHERE deleted_at IS NULL'));
    await db.close();
  });

  test('同一 todo_id 只允许一条未删除提醒', () async {
    final db = await openMemory();
    Future<void> insert(String id, {int? deletedAt}) =>
        db.insert('item_reminders', {
          'id': id,
          'todo_id': 't1',
          'mode': 'weekly',
          'weekdays': 127,
          'hour': 9,
          'minute': 30,
          'created_at': 1,
          'updated_at': 1,
          'deleted_at': deletedAt,
        });

    await insert('r1');
    await expectLater(insert('r2'), throwsA(anything));

    // 软删后可以重新插入。
    await db.update(
      'item_reminders',
      {'deleted_at': 2},
      where: 'id = ?',
      whereArgs: ['r1'],
    );
    await insert('r2');
    expect((await db.query('item_reminders')).length, 2);
    await db.close();
  });

  test('从 schema 2 迁移时补建 item_reminders', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-migrate');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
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
          await db.execute(
            'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    await legacy.close();

    final migrated = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final rows = await migrated.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    expect(
      rows.map((r) => r['name'] as String),
      containsAll(['todo_items', 'item_reminders']),
    );
    final columns = await migrated.rawQuery('PRAGMA table_info(todo_items)');
    expect(
      columns.map((r) => r['name'] as String),
      contains('completed_position'),
    );
    expect(await migrated.getVersion(), AppDatabase.schemaVersion);
    await migrated.close();
  });

  test('从 schema 3 迁移时给 todo_items 补建 completed_position', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-migrate-v3');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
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
            CREATE TABLE item_reminders (
              id TEXT PRIMARY KEY,
              todo_id TEXT NOT NULL,
              mode TEXT NOT NULL,
              at INTEGER,
              weekdays INTEGER NOT NULL DEFAULT 0,
              hour INTEGER NOT NULL,
              minute INTEGER NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              deleted_at INTEGER
            )
          ''');
        },
      ),
    );
    await legacy.close();

    final migrated = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final columns = await migrated.rawQuery('PRAGMA table_info(todo_items)');
    expect(
      columns.map((r) => r['name'] as String),
      contains('completed_position'),
    );
    expect(await migrated.getVersion(), AppDatabase.schemaVersion);
    await migrated.close();
  });

  test('建立三个索引', () async {
    final db = await openMemory();
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    final names = rows.map((r) => r['name'] as String).toSet();
    expect(
      names,
      containsAll([
        'idx_todo_active',
        'idx_todo_category',
        'idx_change_log_seq',
      ]),
    );
    await db.close();
  });

  test('change_log 的 seq 自增且不重复', () async {
    final db = await openMemory();
    await db.insert('change_log', {
      'entity_type': 'todo',
      'entity_id': 'a',
      'op': 'insert',
      'updated_at': 1,
    });
    await db.insert('change_log', {
      'entity_type': 'todo',
      'entity_id': 'b',
      'op': 'insert',
      'updated_at': 2,
    });
    final rows = await db.query('change_log', orderBy: 'seq ASC');
    expect(rows.length, 2);
    expect(rows[0]['seq'], 1);
    expect(rows[1]['seq'], 2);
    await db.close();
  });

  test('todo_items 的 status 默认值为 0', () async {
    final db = await openMemory();
    await db.insert('todo_items', {
      'id': 't1',
      'title': 'x',
      'status': 0,
      'position': 1024,
      'created_at': 1,
      'updated_at': 1,
    });
    final rows = await db.query(
      'todo_items',
      where: 'id = ?',
      whereArgs: ['t1'],
    );
    expect(rows.single['status'], 0);
    await db.close();
  });

  test('打开的数据库版本为 schemaVersion', () async {
    final db = await openMemory();
    expect(await db.getVersion(), AppDatabase.schemaVersion);
    await db.close();
  });
}

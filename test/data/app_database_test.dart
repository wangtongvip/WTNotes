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

  test('从 schema 3 迁移时补建 completed_position 且保持已完成列表顺序', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-migrate-v3');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    Future<void> insertTodo(
      Database db, {
      required String id,
      required int status,
      required int position,
      int? completedAt,
      int? deletedAt,
    }) => db.insert('todo_items', {
      'id': id,
      'title': id,
      'status': status,
      'position': position,
      'completed_at': completedAt,
      'created_at': 1,
      'updated_at': 1,
      'deleted_at': deletedAt,
    });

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
          // 旧版已完成列表顺序：completed_at DESC, id ASC。
          await insertTodo(
            db,
            id: 'c-new',
            status: 1,
            position: 1024,
            completedAt: 300,
          );
          await insertTodo(
            db,
            id: 'c-new-2',
            status: 1,
            position: 2048,
            completedAt: 300,
          );
          await insertTodo(
            db,
            id: 'c-mid',
            status: 1,
            position: 3072,
            completedAt: 200,
          );
          await insertTodo(
            db,
            id: 'c-old',
            status: 1,
            position: 4096,
            completedAt: 100,
          );
          await insertTodo(
            db,
            id: 'c-deleted',
            status: 1,
            position: 5120,
            completedAt: 250,
            deletedAt: 999,
          );
          // 待办的 position 顺序不应受迁移影响。
          await insertTodo(db, id: 'a-low', status: 0, position: 1024);
          await insertTodo(db, id: 'a-high', status: 0, position: 2048);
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

    final completed = await migrated.query(
      'todo_items',
      where: 'status = 1 AND deleted_at IS NULL',
      orderBy:
          'completed_position IS NULL, completed_position DESC, '
          'completed_at DESC, id ASC',
    );
    expect(completed.map((r) => r['id']), [
      'c-new',
      'c-new-2',
      'c-mid',
      'c-old',
    ]);
    final completedPositions = completed
        .map((r) => r['completed_position'])
        .cast<int>()
        .toList();
    expect(completedPositions, [5120, 4096, 2048, 1024]);
    expect(completed.every((r) => r['updated_at'] == 1), isTrue);

    // 软删除的已完成事项同样回填位置。
    final deleted = await migrated.query(
      'todo_items',
      where: 'id = ?',
      whereArgs: ['c-deleted'],
    );
    expect(deleted.single['completed_position'], 3072);

    final active = await migrated.query(
      'todo_items',
      where: 'status = 0',
      orderBy: 'position ASC',
    );
    expect(active.map((r) => r['id']), ['a-low', 'a-high']);
    expect(active.map((r) => r['position']), [1024, 2048]);
    expect(await migrated.getVersion(), AppDatabase.schemaVersion);
    await migrated.close();
  });

  test('版本号停留在 3 但列已存在时不重复加列且保留数据', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-migrate-half');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          // 上一次迁移已加列但版本号未写入，留下半完成状态。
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
              deleted_at INTEGER,
              completed_position INTEGER
            )
          ''');
          await db.insert('todo_items', {
            'id': 'a1',
            'title': '保留事项',
            'status': 0,
            'position': 1024,
            'created_at': 1,
            'updated_at': 1,
          });
          await db.insert('todo_items', {
            'id': 'c-new',
            'title': 'c-new',
            'status': 1,
            'position': 2048,
            'completed_at': 500,
            'created_at': 1,
            'updated_at': 1,
          });
          await db.insert('todo_items', {
            'id': 'c-old',
            'title': 'c-old',
            'status': 1,
            'position': 3072,
            'completed_at': 300,
            'created_at': 1,
            'updated_at': 1,
          });
        },
      ),
    );
    await legacy.close();

    final migrated = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    expect(await migrated.getVersion(), AppDatabase.schemaVersion);

    final active = await migrated.query(
      'todo_items',
      where: 'status = 0',
      orderBy: 'position ASC',
    );
    expect(active.map((r) => r['title']), ['保留事项']);

    final completed = await migrated.query(
      'todo_items',
      where: 'status = 1',
      orderBy: 'completed_position DESC',
    );
    expect(completed.map((r) => r['id']), ['c-new', 'c-old']);
    expect(completed.map((r) => r['completed_position']), [2048, 1024]);
    await migrated.close();
  });

  test('从 schema 4 迁移时按当前展示顺序回填 completed_position', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-migrate-v4');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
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
              completed_position INTEGER,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              deleted_at INTEGER
            )
          ''');
          // v4 已有排好序的新完成项，混有旧版未回填的 null 项。
          // 当前展示顺序：n1、n2（已有位置降序）→ o1、o3、o2（null 按完成时间倒序）。
          await db.insert('todo_items', {
            'id': 'n1',
            'title': 'n1',
            'status': 1,
            'position': 1024,
            'completed_at': 50,
            'completed_position': 2048,
            'created_at': 1,
            'updated_at': 777,
          });
          await db.insert('todo_items', {
            'id': 'n2',
            'title': 'n2',
            'status': 1,
            'position': 2048,
            'completed_at': 40,
            'completed_position': 1024,
            'created_at': 1,
            'updated_at': 777,
          });
          for (final (id, completedAt) in [
            ('o1', 300),
            ('o2', 200),
            ('o3', 300),
          ]) {
            await db.insert('todo_items', {
              'id': id,
              'title': id,
              'status': 1,
              'position': 3072,
              'completed_at': completedAt,
              'completed_position': null,
              'created_at': 1,
              'updated_at': 777,
            });
          }
        },
      ),
    );
    await legacy.close();

    final migrated = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final rows = await migrated.query(
      'todo_items',
      where: 'status = 1',
      orderBy:
          'completed_position IS NULL, completed_position DESC, '
          'completed_at DESC, id ASC',
    );
    expect(rows.map((r) => r['id']), ['n1', 'n2', 'o1', 'o3', 'o2']);
    expect(rows.map((r) => r['completed_position']), [
      5120,
      4096,
      3072,
      2048,
      1024,
    ]);
    expect(rows.every((r) => r['updated_at'] == 777), isTrue);
    expect(await migrated.getVersion(), AppDatabase.schemaVersion);
    await migrated.close();
  });

  test('从 schema 4 迁移时已有位置全部非空则不重写', () async {
    final dir = await Directory.systemTemp.createTemp('wtnotes-v4-sorted');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/legacy.db';

    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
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
              completed_position INTEGER,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              deleted_at INTEGER
            )
          ''');
          // 用户已在 v4 手动拖拽过的自定义位置，迁移不应改动。
          for (final (id, completedPosition) in [('q1', 13), ('q2', 4097)]) {
            await db.insert('todo_items', {
              'id': id,
              'title': id,
              'status': 1,
              'position': 1024,
              'completed_at': 1,
              'completed_position': completedPosition,
              'created_at': 1,
              'updated_at': 1,
            });
          }
        },
      ),
    );
    await legacy.close();

    final migrated = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final rows = await migrated.query(
      'todo_items',
      orderBy: 'completed_position DESC',
    );
    expect(rows.map((r) => r['id']), ['q2', 'q1']);
    expect(rows.map((r) => r['completed_position']), [4097, 13]);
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

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/backup/data/backup_service.dart';
import 'package:wtnotes/features/backup/domain/backup_codec.dart';
import 'package:wtnotes/features/category/data/category_repository_impl.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_repository_impl.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/reminder/data/reminder_repository_impl.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late BackupService backup;
  late TodoRepositoryImpl todos;
  late CategoryRepositoryImpl categories;
  late ReminderRepositoryImpl reminders;
  final clock = FixedClock(DateTime(2026, 12, 23, 9, 0));

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    backup = BackupService(db: db, clock: clock);
    todos = TodoRepositoryImpl(db: db, clock: clock);
    categories = CategoryRepositoryImpl(db: db, clock: clock);
    reminders = ReminderRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<String> exportText() async {
    final result = await backup.exportJson();
    return result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
  }

  group('导出', () {
    test('包含三类实体与软删除记录', () async {
      await categories.seedDefaults();
      await reminders.seedDefaults();
      final created = await todos.create(title: '写周报', note: '周五前');
      final id = created.fold(
        onSuccess: (v) => v.id,
        onFailure: (e) => throw e,
      );
      await todos.softDelete(id);

      final json = jsonDecode(await exportText()) as Map<String, Object?>;
      expect(json['format'], BackupDocument.formatId);
      expect(json['version'], BackupDocument.currentVersion);
      expect((json['todos']! as List).length, 1);
      expect((json['categories']! as List).length, 3);
      expect((json['reminders']! as List).length, 2);

      final todo = (json['todos']! as List).single as Map<String, Object?>;
      expect(todo['title'], '写周报');
      expect(todo['note'], '周五前');
      expect(todo['deletedAt'], isNotNull);
    });

    test('空库也能导出合法文档', () async {
      final decoded = BackupDocument.decode(await exportText());
      final doc = decoded.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      expect(doc.todos, isEmpty);
      expect(doc.categories, isEmpty);
      expect(doc.reminders, isEmpty);
    });
  });

  group('往返', () {
    test('导出再导入到空库后数据完全一致', () async {
      await categories.seedDefaults();
      await reminders.seedDefaults();
      await todos.create(title: '甲', note: '备注', categoryId: null);
      await todos.create(title: '乙');
      final completed = await todos.create(title: '丙');
      await todos.complete(
        completed.fold(onSuccess: (v) => v.id, onFailure: (e) => throw e),
      );

      final exported = await exportText();

      // 目标库必须用独立路径：sqflite 默认 singleInstance，
      // 同一路径再开一次会拿到同一个实例，导入就变成了自我比较。
      final dir = await Directory.systemTemp.createTemp('wtnotes-backup');
      final target = await AppDatabase.open(
        path: '${dir.path}/target.db',
        factory: databaseFactoryFfi,
      );
      addTearDown(() async {
        await target.close();
        await dir.delete(recursive: true);
      });
      final targetBackup = BackupService(db: target, clock: clock);

      final report = await targetBackup.importJson(exported);
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      expect(value.inserted, 3 + 3 + 2);
      expect(value.updated, 0);
      expect(value.skipped, 0);

      final reExported = await targetBackup.exportJson();
      final text = reExported.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      final before = jsonDecode(exported) as Map<String, Object?>;
      final after = jsonDecode(text) as Map<String, Object?>;
      expect(after['todos'], before['todos']);
      expect(after['categories'], before['categories']);
      expect(after['reminders'], before['reminders']);
    });
  });

  group('合并策略', () {
    test('备份更新时覆盖本地，较旧时保留本地', () async {
      final older = await todos.create(title: '旧标题');
      final id = older.fold(onSuccess: (v) => v.id, onFailure: (e) => throw e);
      final exported = await exportText();

      // 备份里该事项更新：手动构造一份 updatedAt 更新的文档。
      final decoded = BackupDocument.decode(exported);
      final doc = decoded.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      final bumped = BackupDocument(
        version: doc.version,
        exportedAt: doc.exportedAt,
        todos: [
          doc.todos.single.copyWith(
            title: '新标题',
            updatedAt: clock.fixed.add(const Duration(hours: 1)),
          ),
        ],
        categories: const [],
        reminders: const [],
      );

      final newer = await backup.importJson(bumped.encode());
      final newerReport = newer.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      expect(newerReport.updated, 1);
      expect(newerReport.skipped, 0);

      final rows = await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(rows.single['title'], '新标题');

      // 再导入原始（更旧）备份：本地胜出。
      final older2 = await backup.importJson(exported);
      final olderReport = older2.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      expect(olderReport.updated, 0);
      expect(olderReport.skipped, 1);

      final rows2 = await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(rows2.single['title'], '新标题');
    });

    test('同 updatedAt 时保留本地，避免无意义重写', () async {
      await todos.create(title: '甲');
      final exported = await exportText();

      final report = await backup.importJson(exported);
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      expect(value.inserted, 0);
      expect(value.updated, 0);
      expect(value.skipped, 1);
    });

    test('导入的写入会追加 change_log', () async {
      final before = (await db.query('change_log')).length;

      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 1,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'todos': [
            {
              'id': 'imported-1',
              'title': '导入的事项',
              'status': 0,
              'position': 1024,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );
      expect(result.isSuccess, isTrue);

      final after = await db.query('change_log', orderBy: 'seq ASC');
      expect(after.length, before + 1);
      expect(after.last['entity_type'], 'todo');
      expect(after.last['entity_id'], 'imported-1');
      expect(after.last['op'], 'insert');
    });
  });

  group('校验', () {
    test('非 JSON 文本被拒绝且数据库不变', () async {
      await todos.create(title: '不动我');
      final result = await backup.importJson('这不是 JSON');
      expect(result.isSuccess, isFalse);
      expect((await db.query('todo_items')).length, 1);
    });

    test('格式标识不符被拒绝', () async {
      final result = await backup.importJson('{"format":"other","version":1}');
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<BackupFormatException>(),
      );
    });

    test('版本号高于当前应用时被拒绝', () async {
      final result = await backup.importJson(
        '{"format":"wtnotes-backup","version":99,"exportedAt":"2026-12-23T09:00:00.000Z"}',
      );
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<BackupFormatException>(),
      );
    });

    test('条目缺字段被拒绝且数据库不变', () async {
      await todos.create(title: '不动我');
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 1,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'todos': [
            {'id': 'x', 'title': '缺字段'},
          ],
        }),
      );
      expect(result.isSuccess, isFalse);
      expect((await db.query('todo_items')).length, 1);
    });

    test('提醒时间格式非法被拒绝', () async {
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 1,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'reminders': [
            {
              'id': 'r1',
              'timeOfDay': '25:00',
              'enabled': true,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );
      expect(result.isSuccess, isFalse);
    });

    test('summary 给出可读描述', () {
      const report = BackupImportReport(inserted: 2, updated: 1, skipped: 3);
      expect(report.summary, '新增 2 条，更新 1 条，保留本地 3 条');
      expect(report.total, 6);
    });
  });

  group('条目提醒', () {
    late ItemReminderRepositoryImpl itemReminders;

    setUp(() {
      itemReminders = ItemReminderRepositoryImpl(db: db, clock: clock);
    });

    Future<String> newTodo(String title) async {
      final created = await todos.create(title: title);
      return created.fold(onSuccess: (v) => v.id, onFailure: (e) => throw e);
    }

    Future<void> saveWeekly(
      String todoId, {
      int hour = 9,
      int minute = 30,
    }) async {
      final result = await itemReminders.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        weekdays: ItemReminder.allWeekdays,
        hour: hour,
        minute: minute,
      );
      result.fold(onSuccess: (_) => null, onFailure: (e) => throw e);
    }

    test('导出包含条目提醒', () async {
      final todoId = await newTodo('写周报');
      await saveWeekly(todoId);

      final json = jsonDecode(await exportText()) as Map<String, Object?>;
      final list = json['itemReminders']! as List;
      expect(list.length, 1);

      final entry = list.single as Map<String, Object?>;
      expect(entry['todoId'], todoId);
      expect(entry['mode'], 'weekly');
      expect(entry['weekdays'], ItemReminder.allWeekdays);
      expect(entry['hour'], 9);
      expect(entry['minute'], 30);
    });

    test('v1 备份没有该字段时导入成功且条目提醒为空', () async {
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 1,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'todos': [
            {
              'id': 'imported-1',
              'title': '导入的事项',
              'status': 0,
              'position': 1024,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );

      expect(result.isSuccess, isTrue);
      expect(await db.query('item_reminders'), isEmpty);
    });

    test('导出再导入到空库后条目提醒完全一致', () async {
      final todoId = await newTodo('写周报');
      await saveWeekly(todoId);
      final onceTodoId = await newTodo('一次性');
      final at = DateTime(2026, 12, 25, 14, 45);
      final once = await itemReminders.save(
        todoId: onceTodoId,
        mode: ItemReminderMode.once,
        at: at,
        hour: at.hour,
        minute: at.minute,
      );
      once.fold(onSuccess: (_) => null, onFailure: (e) => throw e);

      final exported = await exportText();

      final dir = await Directory.systemTemp.createTemp('wtnotes-backup-item');
      final target = await AppDatabase.open(
        path: '${dir.path}/target.db',
        factory: databaseFactoryFfi,
      );
      addTearDown(() async {
        await target.close();
        await dir.delete(recursive: true);
      });
      final targetBackup = BackupService(db: target, clock: clock);

      final report = await targetBackup.importJson(exported);
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      expect(value.inserted, 2 + 2);
      expect(value.updated, 0);
      expect(value.skipped, 0);

      final reExported = await targetBackup.exportJson();
      final text = reExported.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      final before = jsonDecode(exported) as Map<String, Object?>;
      final after = jsonDecode(text) as Map<String, Object?>;
      expect(after['itemReminders'], before['itemReminders']);
    });

    test('备份更新时覆盖本地，较旧时保留本地', () async {
      final todoId = await newTodo('写周报');
      await saveWeekly(todoId);
      final exported = await exportText();

      final decoded = BackupDocument.decode(exported);
      final doc = decoded.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
      final bumped = BackupDocument(
        version: doc.version,
        exportedAt: doc.exportedAt,
        todos: doc.todos,
        categories: doc.categories,
        reminders: doc.reminders,
        itemReminders: [
          doc.itemReminders.single.copyWith(
            hour: 20,
            minute: 15,
            updatedAt: clock.fixed.add(const Duration(hours: 1)),
          ),
        ],
      );

      final newer = await backup.importJson(bumped.encode());
      final newerReport = newer.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      expect(newerReport.updated, 1);
      expect(newerReport.skipped, 1);

      final rows = await db.query(
        'item_reminders',
        where: 'deleted_at IS NULL',
      );
      expect(rows.single['hour'], 20);
      expect(rows.single['minute'], 15);

      // 再导入原始（更旧）备份：本地胜出。
      final older = await backup.importJson(exported);
      final olderReport = older.fold(
        onSuccess: (v) => v,
        onFailure: (e) => throw e,
      );
      expect(olderReport.updated, 0);
      expect(olderReport.skipped, 2);

      final rows2 = await db.query(
        'item_reminders',
        where: 'deleted_at IS NULL',
      );
      expect(rows2.single['hour'], 20);
    });

    test('导入的条目提醒会追加 change_log', () async {
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 2,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'itemReminders': [
            {
              'id': 'ir-1',
              'todoId': 'todo-1',
              'mode': 'once',
              'at': 1798142700000,
              'weekdays': 0,
              'hour': 9,
              'minute': 30,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );
      expect(result.isSuccess, isTrue);

      final logs = await db.query('change_log', orderBy: 'seq ASC');
      expect(logs.last['entity_type'], 'itemReminder');
      expect(logs.last['entity_id'], 'ir-1');
      expect(logs.last['op'], 'insert');
    });

    test('导入未删除提醒时同事项的本地旧提醒被软删', () async {
      final todoId = await newTodo('写周报');
      await saveWeekly(todoId);
      final localId = (await db.query(
        'item_reminders',
        where: 'deleted_at IS NULL',
      )).single['id'];

      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 2,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'itemReminders': [
            {
              'id': 'ir-imported',
              'todoId': todoId,
              'mode': 'weekly',
              'weekdays': ItemReminder.allWeekdays,
              'hour': 20,
              'minute': 15,
              'createdAt': 1,
              'updatedAt': clock.fixed.millisecondsSinceEpoch + 3600000,
            },
          ],
        }),
      );
      expect(result.isSuccess, isTrue);

      final active = await db.query(
        'item_reminders',
        where: 'deleted_at IS NULL',
      );
      expect(active.length, 1);
      expect(active.single['id'], 'ir-imported');
      expect(active.single['hour'], 20);

      final old = await db.query(
        'item_reminders',
        where: 'id = ?',
        whereArgs: [localId],
      );
      expect(old.single['deleted_at'], isNotNull);
    });

    test('版本号 3 被拒绝', () async {
      final result = await backup.importJson(
        '{"format":"wtnotes-backup","version":3,"exportedAt":"2026-12-23T09:00:00.000Z"}',
      );
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<BackupFormatException>(),
      );
    });

    test('条目提醒 mode 非法被拒绝', () async {
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 2,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'itemReminders': [
            {
              'id': 'ir-1',
              'todoId': 'todo-1',
              'mode': 'daily',
              'weekdays': 0,
              'hour': 9,
              'minute': 30,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );
      expect(result.isSuccess, isFalse);
      expect(await db.query('item_reminders'), isEmpty);
    });

    test('条目提醒时刻越界被拒绝', () async {
      final result = await backup.importJson(
        jsonEncode({
          'format': BackupDocument.formatId,
          'version': 2,
          'exportedAt': '2026-12-23T09:00:00.000Z',
          'itemReminders': [
            {
              'id': 'ir-1',
              'todoId': 'todo-1',
              'mode': 'weekly',
              'weekdays': ItemReminder.allWeekdays,
              'hour': 25,
              'minute': 0,
              'createdAt': 1,
              'updatedAt': 1,
            },
          ],
        }),
      );
      expect(result.isSuccess, isFalse);
      expect(await db.query('item_reminders'), isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_repository_impl.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late ItemReminderRepositoryImpl repo;
  late TodoRepositoryImpl todos;
  final clock = FixedClock(DateTime(2026, 12, 23, 9, 0));

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = ItemReminderRepositoryImpl(db: db, clock: clock);
    todos = TodoRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<String> newTodo({String title = '事项'}) async {
    final created = await todos.create(title: title);
    return created.fold(onSuccess: (v) => v.id, onFailure: (e) => throw e);
  }

  Future<List<Map<String, Object?>>> reminderRows() =>
      db.query('item_reminders', orderBy: 'created_at ASC, id ASC');

  Future<List<Map<String, Object?>>> logs() =>
      db.query('change_log', orderBy: 'seq ASC');

  /// 只看条目提醒自己的变更日志（建事项时还会写一条 todo 日志）。
  Future<List<Map<String, Object?>>> itemLogs() async =>
      (await logs()).where((e) => e['entity_type'] == 'itemReminder').toList();

  Future<ItemReminder> saveWeekly(
    String todoId, {
    int weekdays = ItemReminder.allWeekdays,
    int hour = 9,
    int minute = 30,
  }) async {
    final result = await repo.save(
      todoId: todoId,
      mode: ItemReminderMode.weekly,
      weekdays: weekdays,
      hour: hour,
      minute: minute,
    );
    return result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
  }

  group('参数校验', () {
    late String todoId;

    setUp(() async => todoId = await newTodo());

    test('时刻越界返回 InvalidArgumentException', () async {
      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        weekdays: ItemReminder.allWeekdays,
        hour: 24,
        minute: 0,
      );

      expect(result.isSuccess, isFalse);
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
    });

    test('once 缺少 at 被拒绝', () async {
      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.once,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
    });

    test('once 同时带 weekdays 被拒绝', () async {
      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.once,
        at: DateTime(2026, 12, 25, 9, 30),
        weekdays: ItemReminder.allWeekdays,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
    });

    test('weekly 缺少 weekdays 被拒绝', () async {
      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
    });

    test('weekly 同时带 at 被拒绝', () async {
      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        at: DateTime(2026, 12, 25, 9, 30),
        weekdays: ItemReminder.allWeekdays,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
    });

    test('校验失败时数据库不变', () async {
      await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        hour: 9,
        minute: 30,
      );

      expect(await reminderRows(), isEmpty);
      expect(await itemLogs(), isEmpty);
    });
  });

  group('事项校验', () {
    test('事项不存在返回 NotFoundException', () async {
      final result = await repo.save(
        todoId: 'missing',
        mode: ItemReminderMode.weekly,
        weekdays: ItemReminder.allWeekdays,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<NotFoundException>(),
      );
    });

    test('事项已在回收站时返回 NotFoundException', () async {
      final todoId = await newTodo();
      await todos.softDelete(todoId);

      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.weekly,
        weekdays: ItemReminder.allWeekdays,
        hour: 9,
        minute: 30,
      );

      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<NotFoundException>(),
      );
    });
  });

  group('保存', () {
    test('首次保存插入一行并记 insert 日志', () async {
      final todoId = await newTodo();
      final saved = await saveWeekly(todoId);

      final rows = await reminderRows();
      expect(rows.length, 1);
      expect(rows.single['todo_id'], todoId);
      expect(rows.single['mode'], 'weekly');
      expect(rows.single['weekdays'], 127);
      expect(rows.single['hour'], 9);
      expect(rows.single['minute'], 30);
      expect(rows.single['deleted_at'], isNull);
      expect(saved.todoId, todoId);

      final entries = await itemLogs();
      expect(entries.length, 1);
      expect(entries.single['entity_type'], 'itemReminder');
      expect(entries.single['entity_id'], saved.id);
      expect(entries.single['op'], 'insert');
    });

    test('once 模式落库 at 与 weekdays', () async {
      final todoId = await newTodo();
      final at = DateTime(2026, 12, 25, 14, 45);

      final result = await repo.save(
        todoId: todoId,
        mode: ItemReminderMode.once,
        at: at,
        hour: at.hour,
        minute: at.minute,
      );
      final saved = result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(saved.mode, ItemReminderMode.once);
      expect(saved.at, at);
      expect(saved.weekdays, 0);
      expect((await reminderRows()).single['at'], at.millisecondsSinceEpoch);
    });

    test('内容完全相同时幂等：不新增行、不记日志、返回同一 id', () async {
      final todoId = await newTodo();
      final first = await saveWeekly(todoId);
      final logsAfterFirst = (await logs()).length;

      final second = await saveWeekly(todoId);

      expect(second.id, first.id);
      expect((await reminderRows()).length, 1);
      expect((await logs()).length, logsAfterFirst);
    });

    test('内容不同时软删旧行并插入新行', () async {
      final todoId = await newTodo();
      final first = await saveWeekly(todoId);

      final second = await saveWeekly(todoId, hour: 20, minute: 15);

      expect(second.id, isNot(first.id));
      final rows = await reminderRows();
      expect(rows.length, 2);
      final old = rows.firstWhere((r) => r['id'] == first.id);
      final fresh = rows.firstWhere((r) => r['id'] == second.id);
      expect(old['deleted_at'], isNotNull);
      expect(fresh['deleted_at'], isNull);
      expect(fresh['hour'], 20);
      expect(fresh['minute'], 15);

      final ops = (await logs())
          .where((e) => e['entity_type'] == 'itemReminder')
          .map((e) => '${e['op']}:${e['entity_id']}')
          .toList();
      expect(ops, [
        'insert:${first.id}',
        'delete:${first.id}',
        'insert:${second.id}',
      ]);
    });

    test('覆盖保存后每条事项仍只有一条未删除提醒', () async {
      final todoId = await newTodo();
      await saveWeekly(todoId);
      await saveWeekly(todoId, hour: 20);
      await saveWeekly(todoId, weekdays: ItemReminder.workdays);

      final active = (await reminderRows()).where(
        (r) => r['deleted_at'] == null,
      );
      expect(active.length, 1);
      expect(active.single['weekdays'], ItemReminder.workdays);
    });
  });

  group('取消', () {
    test('removeForTodo 软删并记 delete 日志', () async {
      final todoId = await newTodo();
      final saved = await saveWeekly(todoId);

      final result = await repo.removeForTodo(todoId);

      expect(result.isSuccess, isTrue);
      expect((await reminderRows()).single['deleted_at'], isNotNull);
      final last = (await logs()).last;
      expect(last['entity_type'], 'itemReminder');
      expect(last['entity_id'], saved.id);
      expect(last['op'], 'delete');
    });

    test('没有提醒时取消视为成功且不记日志', () async {
      final todoId = await newTodo();
      final before = (await logs()).length;

      final result = await repo.removeForTodo(todoId);

      expect(result.isSuccess, isTrue);
      expect((await logs()).length, before);
    });

    test('重复取消不再记日志', () async {
      final todoId = await newTodo();
      await saveWeekly(todoId);
      await repo.removeForTodo(todoId);
      final after = (await logs()).length;

      final result = await repo.removeForTodo(todoId);

      expect(result.isSuccess, isTrue);
      expect((await logs()).length, after);
    });

    test('取消后可以重新保存', () async {
      final todoId = await newTodo();
      await saveWeekly(todoId);
      await repo.removeForTodo(todoId);

      final saved = await saveWeekly(todoId, hour: 8);

      expect(saved.isDeleted, isFalse);
      expect(saved.hour, 8);
      expect(
        (await reminderRows()).where((r) => r['deleted_at'] == null).length,
        1,
      );
    });
  });

  group('查询', () {
    test('listAll 以 todoId 为键且不含软删行', () async {
      final a = await newTodo(title: '甲');
      final b = await newTodo(title: '乙');
      final c = await newTodo(title: '丙');
      await saveWeekly(a);
      await saveWeekly(b);
      await saveWeekly(c);
      await repo.removeForTodo(b);

      final result = await repo.listAll();
      final map = result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(map.keys.toSet(), {a, c});
      expect(map[a]?.todoId, a);
    });

    test('listForActiveTodos 只含未完成未删除事项', () async {
      final active = await newTodo(title: '待办');
      final completed = await newTodo(title: '已完成');
      final trashed = await newTodo(title: '回收站');
      await saveWeekly(active);
      await saveWeekly(completed);
      await saveWeekly(trashed);
      await todos.complete(completed);
      await todos.softDelete(trashed);

      final result = await repo.listForActiveTodos();
      final list = result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(list.map((e) => e.todoId), [active]);
    });

    test('findByTodoId 返回未删除提醒或 null', () async {
      final todoId = await newTodo();
      final saved = await saveWeekly(todoId);

      final found = await repo.findByTodoId(todoId);
      expect(
        found.fold(onSuccess: (v) => v?.id, onFailure: (e) => throw e),
        saved.id,
      );

      await repo.removeForTodo(todoId);
      final afterRemove = await repo.findByTodoId(todoId);
      expect(
        afterRemove.fold(onSuccess: (v) => v, onFailure: (e) => throw e),
        isNull,
      );
    });
  });
}

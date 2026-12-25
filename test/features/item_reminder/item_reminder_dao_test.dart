import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_dao.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  const dao = ItemReminderDao();
  late Database db;
  final createdAt = DateTime(2026, 12, 23, 9, 0);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async => db.close());

  Future<void> insertTodo(String id, {int status = 0, int? deletedAt}) async {
    await db.insert('todo_items', {
      'id': id,
      'title': '事项 $id',
      'status': status,
      'position': 1024,
      'created_at': 1,
      'updated_at': 1,
      'deleted_at': deletedAt,
    });
  }

  ItemReminder reminder(
    String id,
    String todoId, {
    DateTime? deletedAt,
    ItemReminderMode mode = ItemReminderMode.weekly,
  }) => ItemReminder(
    id: id,
    todoId: todoId,
    mode: mode,
    at: mode == ItemReminderMode.once ? DateTime(2026, 12, 25, 9, 30) : null,
    weekdays: mode == ItemReminderMode.weekly ? ItemReminder.allWeekdays : 0,
    hour: 9,
    minute: 30,
    createdAt: createdAt,
    updatedAt: createdAt,
    deletedAt: deletedAt,
  );

  group('queryForActiveTodos', () {
    test('只返回未完成、未删除事项的未删除提醒', () async {
      await insertTodo('active');
      await insertTodo('completed', status: 1);
      await insertTodo('trashed', deletedAt: 2);
      // 故意不建 orphan 事项：提醒行引用了不存在的事项。

      await dao.insertRow(db, reminder('r1', 'active'));
      await dao.insertRow(db, reminder('r2', 'completed'));
      await dao.insertRow(db, reminder('r3', 'trashed'));
      await dao.insertRow(db, reminder('r4', 'orphan'));
      await dao.insertRow(db, reminder('r5', 'active', deletedAt: createdAt));

      final result = await dao.queryForActiveTodos(db);

      expect(result.map((e) => e.id), ['r1']);
    });

    test('按 todo_id 升序', () async {
      await insertTodo('b');
      await insertTodo('a');
      await dao.insertRow(db, reminder('r1', 'b'));
      await dao.insertRow(db, reminder('r2', 'a'));

      final result = await dao.queryForActiveTodos(db);

      expect(result.map((e) => e.todoId), ['a', 'b']);
    });
  });

  group('queryActive / queryAll', () {
    test('queryActive 排除软删除，queryAll 全量返回', () async {
      await dao.insertRow(db, reminder('r1', 't1'));
      await dao.insertRow(db, reminder('r2', 't2', deletedAt: createdAt));

      expect((await dao.queryActive(db)).map((e) => e.id), ['r1']);
      expect((await dao.queryAll(db)).map((e) => e.id), ['r1', 'r2']);
      expect(await dao.countActive(db), 1);
    });
  });

  group('findByTodoId / findById', () {
    test('findByTodoId 只返回未删除行', () async {
      await dao.insertRow(db, reminder('r1', 't1'));
      await dao.insertRow(db, reminder('r2', 't1', deletedAt: createdAt));

      final found = await dao.findByTodoId(db, 't1');

      expect(found?.id, 'r1');
      expect(await dao.findByTodoId(db, 'missing'), isNull);
      expect(await dao.findById(db, 'r2'), isNotNull);
    });
  });

  group('写入', () {
    test('insertRow 往返保留全部字段', () async {
      final original = ItemReminder(
        id: 'r1',
        todoId: 't1',
        mode: ItemReminderMode.once,
        at: DateTime(2026, 12, 25, 14, 45),
        weekdays: 0,
        hour: 14,
        minute: 45,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      await dao.insertRow(db, original);

      expect(await dao.findById(db, 'r1'), original);
    });

    test('upsertRow 覆盖同 id', () async {
      await dao.insertRow(db, reminder('r1', 't1'));
      await dao.upsertRow(
        db,
        reminder('r1', 't1').copyWith(hour: 20, minute: 15),
      );

      final row = await dao.findById(db, 'r1');
      expect(row?.hour, 20);
      expect(row?.minute, 15);
      expect((await db.query('item_reminders')).length, 1);
    });

    test('softDeleteRow 只影响未删除行', () async {
      await dao.insertRow(db, reminder('r1', 't1'));

      expect(
        await dao.softDeleteRow(db, id: 'r1', at: DateTime(2026, 12, 24)),
        1,
      );
      expect(
        await dao.softDeleteRow(db, id: 'r1', at: DateTime(2026, 12, 25)),
        0,
      );
      expect((await dao.findById(db, 'r1'))?.isDeleted, isTrue);
    });
  });

  group('物理删除', () {
    test('purgeForTodo 删除该事项的全部行（含软删除）', () async {
      await dao.insertRow(db, reminder('r1', 't1'));
      await dao.insertRow(db, reminder('r2', 't1', deletedAt: createdAt));
      await dao.insertRow(db, reminder('r3', 't2'));

      expect(await dao.purgeForTodo(db, 't1'), 2);
      expect((await db.query('item_reminders')).map((r) => r['id']), ['r3']);
    });

    test('purgeForTodos 批量删除', () async {
      await dao.insertRow(db, reminder('r1', 't1'));
      await dao.insertRow(db, reminder('r2', 't2'));
      await dao.insertRow(db, reminder('r3', 't3'));

      expect(await dao.purgeForTodos(db, ['t1', 't2']), 2);
      expect((await db.query('item_reminders')).map((r) => r['id']), ['r3']);
    });

    test('purgeForTodos 空列表不查询也不抛异常', () async {
      await dao.insertRow(db, reminder('r1', 't1'));

      expect(await dao.purgeForTodos(db, const []), 0);
      expect((await db.query('item_reminders')).length, 1);
    });

    test('purgeForTodo 找不到时返回 0', () async {
      expect(await dao.purgeForTodo(db, 'missing'), 0);
    });
  });
}

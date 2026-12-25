import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_dao.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_repository_impl.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  const dao = TodoDao();
  late Database db;
  late TodoRepositoryImpl repo;
  late ChangeLogDao changeLogDao;
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    changeLogDao = const ChangeLogDao();
    repo = TodoRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<TodoItem> createOne({String title = '事项', String? categoryId}) async =>
      (await repo.create(title: title, categoryId: categoryId)).valueOrNull!;

  Object? errorOf<T>(Result<T> result) =>
      result.fold(onSuccess: (_) => null, onFailure: (e) => e);

  /// 用指定时刻软删除，便于构造不同的 deleted_at。
  Future<void> softDeleteAt(TodoItem item, DateTime at) async {
    await TodoRepositoryImpl(db: db, clock: FixedClock(at)).softDelete(item.id);
  }

  group('listDeleted', () {
    test('只返回已删除事项，按删除时间倒序', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await createOne(title: 'C');
      await softDeleteAt(a, now);
      await softDeleteAt(b, now.add(const Duration(hours: 1)));

      final list = (await repo.listDeleted()).valueOrNull!;
      expect(list.map((e) => e.title), ['B', 'A']);
    });

    test('支持分类与关键字过滤', () async {
      final a = await createOne(title: '周报', categoryId: 'c1');
      final b = await createOne(title: '牛奶', categoryId: 'c1');
      final c = await createOne(title: '周报', categoryId: 'c2');
      for (final item in [a, b, c]) {
        await repo.softDelete(item.id);
      }

      final byCategory = (await repo.listDeleted(categoryId: 'c1'))
          .valueOrNull!;
      expect(byCategory.map((e) => e.id).toSet(), {a.id, b.id});

      final byKeyword = (await repo.listDeleted(keyword: '周报')).valueOrNull!;
      expect(byKeyword.map((e) => e.id).toSet(), {a.id, c.id});
    });

    test('回收站为空时返回空列表', () async {
      await createOne();

      expect((await repo.listDeleted()).valueOrNull!, isEmpty);
    });
  });

  group('restore', () {
    test('清空 deleted_at、保留 position、刷新 updated_at 并回到原位置', () async {
      final a = await createOne(title: 'A');
      await createOne(title: 'B');
      await repo.softDelete(a.id);

      final later = now.add(const Duration(hours: 2));
      final restored = (await TodoRepositoryImpl(
        db: db,
        clock: FixedClock(later),
      ).restore(a.id)).valueOrNull!;

      expect(restored.deletedAt, isNull);
      expect(restored.position, a.position);
      expect(restored.status, TodoStatus.active);
      expect(restored.updatedAt, later);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.title), [
        'A',
        'B',
      ]);
    });

    test('已完成事项恢复后仍在已完成列表', () async {
      final a = await createOne();
      await repo.complete(a.id);
      await repo.softDelete(a.id);

      final restored = (await repo.restore(a.id)).valueOrNull!;

      expect(restored.status, TodoStatus.done);
      expect((await repo.listCompleted()).valueOrNull!.map((e) => e.id), [
        a.id,
      ]);
      expect((await repo.listActive()).valueOrNull!, isEmpty);
    });

    test('记一条 update 变更日志', () async {
      final a = await createOne();
      await repo.softDelete(a.id);
      await repo.restore(a.id);

      final logs = await changeLogDao.listAll(db);
      expect(logs.last.entity, ChangeEntity.todo);
      expect(logs.last.entityId, a.id);
      expect(logs.last.op, ChangeOp.update);
    });

    test('活跃事项返回 NotFoundException', () async {
      final a = await createOne();

      expect(errorOf(await repo.restore(a.id)), isA<NotFoundException>());
      expect((await repo.listActive()).valueOrNull!.map((e) => e.id), [a.id]);
    });

    test('不存在的事项返回 NotFoundException', () async {
      expect(errorOf(await repo.restore('missing')), isA<NotFoundException>());
    });
  });

  group('purge', () {
    test('物理删除回收站事项，listDeleted 与 queryAll 均不再包含', () async {
      final a = await createOne();
      await repo.softDelete(a.id);

      expect((await repo.purge(a.id)).isSuccess, isTrue);

      expect((await repo.listDeleted()).valueOrNull!, isEmpty);
      expect(await dao.findById(db, a.id), isNull);
      expect(await dao.queryAll(db), isEmpty);
    });

    test('记一条 delete 变更日志', () async {
      final a = await createOne();
      await repo.softDelete(a.id);
      await repo.purge(a.id);

      final logs = await changeLogDao.listAll(db);
      expect(logs.last.entityId, a.id);
      expect(logs.last.op, ChangeOp.delete);
    });

    test('活跃事项返回 NotFoundException 且行仍在', () async {
      final a = await createOne();

      expect(errorOf(await repo.purge(a.id)), isA<NotFoundException>());
      expect(await dao.findById(db, a.id), isNotNull);
    });
  });

  group('purgeAll', () {
    test('清空回收站，活跃与已完成事项不受影响', () async {
      final gone1 = await createOne(title: 'G1');
      final gone2 = await createOne(title: 'G2');
      await createOne(title: 'A');
      final done = await createOne(title: 'D');
      await repo.complete(done.id);
      await repo.softDelete(gone1.id);
      await repo.softDelete(gone2.id);

      expect((await repo.purgeAll()).isSuccess, isTrue);

      expect((await repo.listDeleted()).valueOrNull!, isEmpty);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.title), ['A']);
      expect((await repo.listCompleted()).valueOrNull!.map((e) => e.title), [
        'D',
      ]);
    });

    test('逐条记 delete 变更日志', () async {
      final a = await createOne();
      final b = await createOne();
      await repo.softDelete(a.id);
      await repo.softDelete(b.id);
      await repo.purgeAll();

      final logs = await changeLogDao.listAll(db);
      final deleted = logs
          .where((e) => e.op == ChangeOp.delete)
          .map((e) => e.entityId)
          .toSet();
      expect(deleted, {a.id, b.id});
    });

    test('回收站为空时不做任何事', () async {
      final a = await createOne();
      final before = (await changeLogDao.listAll(db)).length;

      expect((await repo.purgeAll()).isSuccess, isTrue);

      expect((await changeLogDao.listAll(db)).length, before);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.id), [a.id]);
    });
  });

  group('彻底删除时清理条目提醒', () {
    const itemReminderDao = ItemReminderDao();

    Future<void> saveReminder(String todoId) async {
      final result = await ItemReminderRepositoryImpl(db: db, clock: clock)
          .save(
            todoId: todoId,
            mode: ItemReminderMode.weekly,
            weekdays: ItemReminder.allWeekdays,
            hour: 9,
            minute: 30,
          );
      result.fold(onSuccess: (_) => null, onFailure: (e) => throw e);
    }

    Future<List<String>> reminderTodoIds() async =>
        (await itemReminderDao.queryAll(db)).map((e) => e.todoId).toList();

    test('purge 后该事项的提醒行被物理删除', () async {
      final gone = await createOne(title: 'G');
      final kept = await createOne(title: 'K');
      await saveReminder(gone.id);
      await saveReminder(kept.id);
      await repo.softDelete(gone.id);

      expect((await repo.purge(gone.id)).isSuccess, isTrue);

      expect(await reminderTodoIds(), [kept.id]);
    });

    test('purgeAll 清空回收站事项的提醒，活跃事项的提醒保留', () async {
      final gone = await createOne(title: 'G');
      final active = await createOne(title: 'A');
      await saveReminder(gone.id);
      await saveReminder(active.id);
      await repo.softDelete(gone.id);

      expect((await repo.purgeAll()).isSuccess, isTrue);

      expect(await reminderTodoIds(), [active.id]);
    });

    test('已取消的提醒行也一并清理', () async {
      final a = await createOne();
      await saveReminder(a.id);
      await ItemReminderRepositoryImpl(
        db: db,
        clock: clock,
      ).removeForTodo(a.id);
      await repo.softDelete(a.id);

      await repo.purge(a.id);

      expect(await reminderTodoIds(), isEmpty);
    });
  });
}

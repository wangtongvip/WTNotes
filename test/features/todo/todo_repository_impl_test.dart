import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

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

  Future<TodoItem> createOne({
    String title = '事项',
    String? note,
    DateTime? dueDate,
    String? categoryId,
  }) async {
    final result = await repo.create(
      title: title,
      note: note,
      dueDate: dueDate,
      categoryId: categoryId,
    );
    return result.valueOrNull!;
  }

  Object? errorOf<T>(Result<T> result) =>
      result.fold(onSuccess: (_) => null, onFailure: (e) => e);

  group('create', () {
    test('position 依次追加，初始时间为当前时间', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      expect(a.position, 1024);
      expect(b.position, 2048);
      expect(a.createdAt, now);
      expect(a.updatedAt, now);
      expect(a.status, TodoStatus.active);
      expect(a.completedAt, isNull);
      expect(a.completedPosition, isNull);
    });

    test('标题去空格后为空时失败', () async {
      final result = await repo.create(title: '   ');
      expect(errorOf(result), isA<InvalidArgumentException>());
    });

    test('标题与备注去除首尾空格，空白备注转 null', () async {
      final item = await createOne(title: '  周报  ', note: '   ');
      expect(item.title, '周报');
      expect(item.note, isNull);
    });

    test('截止日期归一化到当日零点', () async {
      final item = await createOne(dueDate: DateTime(2026, 12, 25, 18, 45));
      expect(item.dueDate, DateTime(2026, 12, 25));
    });

    test('不传截止日期时为 null', () async {
      expect((await createOne()).dueDate, isNull);
    });

    test('写入一条 insert 变更日志', () async {
      final item = await createOne();
      final logs = await changeLogDao.listAll(db);
      expect(logs.length, 1);
      expect(logs.single.entity, ChangeEntity.todo);
      expect(logs.single.entityId, item.id);
      expect(logs.single.op, ChangeOp.insert);
    });
  });

  group('listActive / listCompleted', () {
    test('活跃列表按 position 升序', () async {
      await createOne(title: 'A');
      await createOne(title: 'B');
      await createOne(title: 'C');

      final list = (await repo.listActive()).valueOrNull!;
      expect(list.map((e) => e.title), ['A', 'B', 'C']);
    });

    test('完成列表按完成时间降序', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);

      final laterRepo = TodoRepositoryImpl(
        db: db,
        clock: FixedClock(now.add(const Duration(hours: 1))),
      );
      await laterRepo.complete(b.id);

      final list = (await laterRepo.listCompleted()).valueOrNull!;
      expect(list.map((e) => e.title), ['B', 'A']);
    });

    test('支持分类与关键字过滤', () async {
      await createOne(title: '周报', categoryId: 'c1');
      await createOne(title: '周报', categoryId: 'c2');
      await createOne(title: '牛奶', categoryId: 'c1');

      final list = (await repo.listActive(
        categoryId: 'c1',
        keyword: '周报',
      )).valueOrNull!;
      expect(list.length, 1);
      expect(list.single.categoryId, 'c1');
    });
  });

  group('getById', () {
    test('存在时返回实体', () async {
      final item = await createOne(title: '周报');
      expect((await repo.getById(item.id)).valueOrNull!.title, '周报');
    });

    test('不存在时返回 NotFoundException', () async {
      expect(errorOf(await repo.getById('missing')), isA<NotFoundException>());
    });
  });

  group('update', () {
    test('更新标题、备注、截止日期与分类', () async {
      final item = await createOne(title: '旧标题', note: '旧备注');
      final laterRepo = TodoRepositoryImpl(
        db: db,
        clock: FixedClock(now.add(const Duration(hours: 2))),
      );

      final updated = (await laterRepo.update(
        item.copyWith(
          title: '  新标题  ',
          note: '新备注',
          dueDate: DateTime(2026, 12, 31, 20),
          categoryId: 'c1',
        ),
      )).valueOrNull!;

      expect(updated.title, '新标题');
      expect(updated.note, '新备注');
      expect(updated.dueDate, DateTime(2026, 12, 31));
      expect(updated.categoryId, 'c1');
      expect(updated.updatedAt, now.add(const Duration(hours: 2)));
      expect(updated.createdAt, now);
    });

    test('不改动 status、position 与 completedAt', () async {
      final item = await createOne(title: 'A');
      await repo.complete(item.id);
      final completed = (await repo.getById(item.id)).valueOrNull!;

      final updated = (await repo.update(
        completed.copyWith(title: 'B', status: TodoStatus.active, position: 1),
      )).valueOrNull!;

      expect(updated.status, TodoStatus.done);
      expect(updated.position, completed.position);
      expect(updated.completedAt, completed.completedAt);
      expect(updated.completedPosition, completed.completedPosition);
    });

    test('可清除备注、截止日期与分类', () async {
      final item = await createOne(
        title: 'A',
        note: '备注',
        dueDate: DateTime(2026, 12, 31),
        categoryId: 'c1',
      );

      final updated = (await repo.update(
        item.copyWith(note: null, dueDate: null, categoryId: null),
      )).valueOrNull!;

      expect(updated.note, isNull);
      expect(updated.dueDate, isNull);
      expect(updated.categoryId, isNull);
    });

    test('标题为空时失败', () async {
      final item = await createOne();
      expect(
        errorOf(await repo.update(item.copyWith(title: '  '))),
        isA<InvalidArgumentException>(),
      );
    });

    test('更新不存在的事项返回 NotFoundException', () async {
      final ghost = TodoItem(
        id: 'missing',
        title: 'x',
        status: TodoStatus.active,
        position: 1024,
        createdAt: now,
        updatedAt: now,
      );
      expect(errorOf(await repo.update(ghost)), isA<NotFoundException>());
    });

    test('写入一条 update 变更日志', () async {
      final item = await createOne();
      await repo.update(item.copyWith(title: 'B'));
      final logs = await changeLogDao.listAll(db);
      expect(logs.last.op, ChangeOp.update);
      expect(logs.last.entityId, item.id);
    });
  });

  group('complete', () {
    test('设置完成状态与完成时间，并移出活跃列表', () async {
      final item = await createOne(title: 'A');

      final completed = (await repo.complete(item.id)).valueOrNull!;

      expect(completed.status, TodoStatus.done);
      expect(completed.completedAt, now);
      expect(completed.updatedAt, now);
      expect((await repo.listActive()).valueOrNull, isEmpty);
      expect((await repo.listCompleted()).valueOrNull!.length, 1);
    });

    test('完成后追加 completedPosition，新完成事项排在已完成列表最前', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      final completedA = (await repo.complete(a.id)).valueOrNull!;
      final completedB = (await repo.complete(b.id)).valueOrNull!;

      expect(completedA.completedPosition, 1024);
      expect(completedB.completedPosition, 2048);
      final list = (await repo.listCompleted()).valueOrNull!;
      expect(list.map((e) => e.title), ['B', 'A']);
    });

    test('不存在时返回 NotFoundException', () async {
      expect(errorOf(await repo.complete('missing')), isA<NotFoundException>());
    });
  });

  group('reopen', () {
    test('撤销完成后回到活跃列表并保留原 position', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);

      final reopened = (await repo.reopen(a.id)).valueOrNull!;

      expect(reopened.status, TodoStatus.active);
      expect(reopened.completedAt, isNull);
      expect(reopened.completedPosition, isNull);
      expect(reopened.position, a.position);
      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
      expect(b.position, 2048);
    });

    test('已删除事项不能撤销完成', () async {
      final item = await createOne();
      await repo.complete(item.id);
      await repo.softDelete(item.id);

      expect(errorOf(await repo.reopen(item.id)), isA<NotFoundException>());
    });
  });

  group('softDelete', () {
    test('软删除后两个列表都不再包含该事项', () async {
      final item = await createOne();

      expect((await repo.softDelete(item.id)).isSuccess, isTrue);
      expect((await repo.listActive()).valueOrNull, isEmpty);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
    });

    test('数据库中记录仍在且 deleted_at 非空', () async {
      final item = await createOne();
      await repo.softDelete(item.id);

      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: [item.id],
      )).single;
      expect(row['deleted_at'], now.millisecondsSinceEpoch);
    });

    test('不存在时返回 NotFoundException', () async {
      expect(
        errorOf(await repo.softDelete('missing')),
        isA<NotFoundException>(),
      );
    });

    test('写入一条 delete 变更日志', () async {
      final item = await createOne();
      await repo.softDelete(item.id);

      final logs = await changeLogDao.listAll(db);
      expect(logs.last.op, ChangeOp.delete);
      expect(logs.last.entityId, item.id);
    });
  });

  group('clearCompleted', () {
    test('只软删除已完成事项', () async {
      final a = await createOne(title: 'A');
      await createOne(title: 'B');
      await repo.complete(a.id);

      expect((await repo.clearCompleted()).isSuccess, isTrue);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.title), ['B']);
    });

    test('为每条被删除事项写入 delete 日志', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);
      await repo.complete(b.id);

      await repo.clearCompleted();

      final logs = await changeLogDao.listAll(db);
      final deletes = logs.where((e) => e.op == ChangeOp.delete).toList();
      expect(deletes.map((e) => e.entityId).toSet(), {a.id, b.id});
    });

    test('没有已完成事项时不做任何事', () async {
      await createOne();
      final before = (await changeLogDao.listAll(db)).length;

      expect((await repo.clearCompleted()).isSuccess, isTrue);
      expect((await changeLogDao.listAll(db)).length, before);
    });
  });

  group('moveActive（取中点路径）', () {
    test('移到列表顶部时取后一项 position 的一半', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      expect((await repo.moveActive(id: b.id, newIndex: 0)).isSuccess, isTrue);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['B', 'A']);
      expect(active.first.position, 512);
      expect(a.position, 1024);
    });

    test('移到列表底部时取前一项 position 加 gap', () async {
      await createOne(title: 'A');
      final b = await createOne(title: 'B');

      await repo.moveActive(id: b.id, newIndex: 1);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect(active.last.position, 2048);
    });

    test('移到两项之间时取中点', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      final c = await createOne(title: 'C');

      await repo.moveActive(id: c.id, newIndex: 1);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'C', 'B']);
      expect(active[1].position, 1536);
      expect(a.position, 1024);
      expect(b.position, 2048);
    });

    test('移动到原位置不改变顺序', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      await repo.moveActive(id: a.id, newIndex: 0);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect(b.position, 2048);
    });

    test('newIndex 越界时返回 InvalidArgumentException', () async {
      final a = await createOne(title: 'A');
      await createOne(title: 'B');

      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: 2)),
        isA<InvalidArgumentException>(),
      );
      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: -1)),
        isA<InvalidArgumentException>(),
      );
    });

    test('事项不存在或已完成时返回 NotFoundException', () async {
      final a = await createOne(title: 'A');
      await repo.complete(a.id);

      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: 0)),
        isA<NotFoundException>(),
      );
      expect(
        errorOf(await repo.moveActive(id: 'missing', newIndex: 0)),
        isA<NotFoundException>(),
      );
    });

    test('写入一条 update 变更日志', () async {
      await createOne(title: 'A');
      final b = await createOne(title: 'B');
      final before = (await changeLogDao.listAll(db)).length;

      await repo.moveActive(id: b.id, newIndex: 0);

      final logs = await changeLogDao.listAll(db);
      expect(logs.length, before + 1);
      expect(logs.last.op, ChangeOp.update);
      expect(logs.last.entityId, b.id);
    });
  });

  group('moveCompleted', () {
    Future<(TodoItem, TodoItem, TodoItem)> completedThree() async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      final c = await createOne(title: 'C');
      await repo.complete(a.id);
      await repo.complete(b.id);
      await repo.complete(c.id);
      return (a, b, c);
    }

    Future<List<String>> completedTitles() async =>
        (await repo.listCompleted()).valueOrNull!.map((e) => e.title).toList();

    test('移到列表顶部时取上方最大值加 gap', () async {
      final (a, _, _) = await completedThree();
      expect(await completedTitles(), ['C', 'B', 'A']);

      expect(
        (await repo.moveCompleted(id: a.id, newIndex: 0)).isSuccess,
        isTrue,
      );

      expect(await completedTitles(), ['A', 'C', 'B']);
      final moved = (await repo.getById(a.id)).valueOrNull!;
      expect(moved.completedPosition, 4096);
    });

    test('移到列表底部时取下方最小值的一半', () async {
      final (_, _, c) = await completedThree();

      expect(
        (await repo.moveCompleted(id: c.id, newIndex: 2)).isSuccess,
        isTrue,
      );

      expect(await completedTitles(), ['B', 'A', 'C']);
      final moved = (await repo.getById(c.id)).valueOrNull!;
      expect(moved.completedPosition, 512);
    });

    test('移到两项之间时取中点', () async {
      final (a, _, _) = await completedThree();

      expect(
        (await repo.moveCompleted(id: a.id, newIndex: 1)).isSuccess,
        isTrue,
      );

      expect(await completedTitles(), ['C', 'A', 'B']);
      final moved = (await repo.getById(a.id)).valueOrNull!;
      expect(moved.completedPosition, 2560);
    });

    test('重排已完成不改变活跃 position，撤销完成后回到原位置', () async {
      final (a, b, c) = await completedThree();
      final originalPosition = a.position;

      await repo.moveCompleted(id: a.id, newIndex: 0);
      final moved = (await repo.getById(a.id)).valueOrNull!;
      expect(moved.position, originalPosition);

      final reopened = (await repo.reopen(a.id)).valueOrNull!;
      expect(reopened.status, TodoStatus.active);
      expect(reopened.completedPosition, isNull);
      expect(reopened.position, originalPosition);

      await repo.reopen(b.id);
      await repo.reopen(c.id);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.title), [
        'A',
        'B',
        'C',
      ]);
    });

    test('newIndex 越界时返回 InvalidArgumentException', () async {
      final (_, _, c) = await completedThree();

      expect(
        errorOf(await repo.moveCompleted(id: c.id, newIndex: 3)),
        isA<InvalidArgumentException>(),
      );
      expect(
        errorOf(await repo.moveCompleted(id: c.id, newIndex: -1)),
        isA<InvalidArgumentException>(),
      );
    });

    test('事项不存在或未完成时返回 NotFoundException', () async {
      final active = await createOne(title: 'D');
      final (a, _, _) = await completedThree();

      expect(
        errorOf(await repo.moveCompleted(id: active.id, newIndex: 0)),
        isA<NotFoundException>(),
      );
      expect(
        errorOf(await repo.moveCompleted(id: 'missing', newIndex: 0)),
        isA<NotFoundException>(),
      );
      expect(
        (await repo.moveCompleted(id: a.id, newIndex: 0)).isSuccess,
        isTrue,
      );
    });

    test('写入一条 update 变更日志', () async {
      final (a, _, _) = await completedThree();
      final before = (await changeLogDao.listAll(db)).length;

      await repo.moveCompleted(id: a.id, newIndex: 0);

      final logs = await changeLogDao.listAll(db);
      expect(logs.length, before + 1);
      expect(logs.last.op, ChangeOp.update);
      expect(logs.last.entityId, a.id);
    });

    test('邻居缺少 completed_position 时按顺序整体重排', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);
      await repo.complete(b.id);
      await db.update(
        'todo_items',
        {'completed_position': null},
        where: 'id = ?',
        whereArgs: [b.id],
      );
      expect(await completedTitles(), ['A', 'B']);
      final before = (await changeLogDao.listAll(db)).length;

      expect(
        (await repo.moveCompleted(id: a.id, newIndex: 1)).isSuccess,
        isTrue,
      );

      expect(await completedTitles(), ['B', 'A']);
      final movedB = (await repo.getById(b.id)).valueOrNull!;
      final movedA = (await repo.getById(a.id)).valueOrNull!;
      expect(movedB.completedPosition, 2048);
      expect(movedA.completedPosition, 1024);
      final logs = (await changeLogDao.listAll(db)).sublist(before);
      expect(logs.map((e) => e.entityId), [b.id]);
    });
  });
}

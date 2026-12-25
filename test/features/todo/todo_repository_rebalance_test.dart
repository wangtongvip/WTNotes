import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  const dao = TodoDao();
  const changeLogDao = ChangeLogDao();
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  late Database db;
  late TodoRepositoryImpl repo;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = TodoRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  /// 直接写库以构造相邻 position 的密集数据，模拟间隔被消耗殆尽。
  Future<void> seed(String id, int position) => dao.insertRow(
    db,
    TodoItem(
      id: id,
      title: id,
      status: TodoStatus.active,
      position: position,
      createdAt: now,
      updatedAt: now,
    ),
  );

  test('间隔耗尽时整体重排并保持目标顺序', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 1026);
    await seed('d', 2048);

    final result = await repo.moveActive(id: 'd', newIndex: 1);

    expect(result.isSuccess, isTrue);
    final active = (await repo.listActive()).valueOrNull!;
    expect(active.map((e) => e.id), ['a', 'd', 'b', 'c']);
    expect(active.map((e) => e.position), [1024, 2048, 3072, 4096]);
  });

  test('重排只为 position 发生变化的项写日志', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 1026);
    await seed('d', 2048);
    final before = (await changeLogDao.listAll(db)).length;

    await repo.moveActive(id: 'd', newIndex: 1);

    final logs = (await changeLogDao.listAll(db)).sublist(before);
    expect(logs.map((e) => e.entityId).toSet(), {'b', 'c'});
    expect(logs.every((e) => e.op == ChangeOp.update), isTrue);
    expect(logs.every((e) => e.entity == ChangeEntity.todo), isTrue);
  });

  test('重排后新增事项仍追加到末尾', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 2048);
    await repo.moveActive(id: 'c', newIndex: 1);

    final created = (await repo.create(title: '新事项')).valueOrNull!;

    expect(created.position, 4096);
    final active = (await repo.listActive()).valueOrNull!;
    expect(active.map((e) => e.id), ['a', 'c', 'b', created.id]);
  });

  test('重排不改动已完成与已删除事项', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('done', 2048);
    final completed = (await repo.complete('done')).valueOrNull!;
    await seed('c', 3072);

    final result = await repo.moveActive(id: 'c', newIndex: 1);

    expect(result.isSuccess, isTrue);
    final reloaded = (await repo.getById('done')).valueOrNull!;
    expect(reloaded.position, completed.position);
    expect(reloaded.status, TodoStatus.done);
  });
}

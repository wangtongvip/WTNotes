import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/category/data/category_repository_impl.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_log_entry.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 追加日志时必定抛错，用于验证事务原子性。
class _FailingChangeLogDao implements ChangeLogDao {
  const _FailingChangeLogDao();

  @override
  Future<void> append(
    DatabaseExecutor db, {
    required ChangeEntity entity,
    required String entityId,
    required ChangeOp op,
    required DateTime updatedAt,
  }) async {
    throw StateError('日志写入失败');
  }

  @override
  Future<List<ChangeLogEntry>> listAll(Database db) async => const [];

  @override
  Future<int> maxSeq(Database db) async => 0;
}

void main() {
  setUpAll(() => sqfliteFfiInit());

  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);
  const changeLogDao = ChangeLogDao();

  late Database db;
  late TodoRepositoryImpl todoRepo;
  late CategoryRepositoryImpl categoryRepo;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    todoRepo = TodoRepositoryImpl(db: db, clock: clock);
    categoryRepo = CategoryRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<TodoItem> create(
    String title, {
    String? categoryId,
    String? note,
  }) async {
    final result = await todoRepo.create(
      title: title,
      note: note,
      categoryId: categoryId,
      dueDate: DateTime(2026, 12, 25),
    );
    return result.valueOrNull!;
  }

  test('完整的待办生命周期', () async {
    await categoryRepo.seedDefaults();
    final categories = (await categoryRepo.list()).valueOrNull!;
    expect(categories.length, 3);
    final work = categories.first;

    final a = await create('写周报', categoryId: work.id);
    final b = await create('买牛奶');
    final c = await create('读书', note: '第三章');

    await todoRepo.moveActive(id: c.id, newIndex: 0);
    await todoRepo.complete(a.id);

    expect((await todoRepo.listActive()).valueOrNull!.map((e) => e.title), [
      '读书',
      '买牛奶',
    ]);
    expect((await todoRepo.listCompleted()).valueOrNull!.map((e) => e.title), [
      '写周报',
    ]);

    await todoRepo.reopen(a.id);
    expect((await todoRepo.listActive()).valueOrNull!.map((e) => e.title), [
      '读书',
      '写周报',
      '买牛奶',
    ]);

    await todoRepo.softDelete(b.id);
    expect((await todoRepo.listActive()).valueOrNull!.map((e) => e.title), [
      '读书',
      '写周报',
    ]);

    await todoRepo.complete(a.id);
    expect((await todoRepo.clearCompleted()).isSuccess, isTrue);
    expect((await todoRepo.listCompleted()).valueOrNull, isEmpty);
    expect((await todoRepo.listActive()).valueOrNull!.map((e) => e.title), [
      '读书',
    ]);

    final logs = await changeLogDao.listAll(db);
    final seqs = logs.map((e) => e.seq).toList();
    expect(seqs, orderedEquals(seqs.toList()..sort()));
    expect(seqs.toSet().length, seqs.length);
    expect(
      logs.map((e) => e.op).toSet(),
      containsAll([ChangeOp.insert, ChangeOp.update, ChangeOp.delete]),
    );
    expect(
      logs.map((e) => e.entity).toSet(),
      containsAll([ChangeEntity.todo, ChangeEntity.category]),
    );
    expect(await changeLogDao.maxSeq(db), seqs.last);
  });

  test('分类软删除不影响关联事项', () async {
    await categoryRepo.seedDefaults();
    final work = (await categoryRepo.list()).valueOrNull!.first;
    final item = await create('写周报', categoryId: work.id);

    await categoryRepo.softDelete(work.id);

    final reloaded = (await todoRepo.getById(item.id)).valueOrNull!;
    expect(reloaded.categoryId, work.id);
    expect((await categoryRepo.list()).valueOrNull!.length, 2);
  });

  test('变更日志写入失败时业务数据一并回滚', () async {
    final failing = TodoRepositoryImpl(
      db: db,
      clock: clock,
      changeLogDao: const _FailingChangeLogDao(),
    );

    final result = await failing.create(title: '写周报');

    expect(result.isSuccess, isFalse);
    expect(await db.query('todo_items'), isEmpty);
  });

  test('所有写操作均在事务中完成，失败不留脏数据', () async {
    final item = await create('写周报');
    final before = await db.query('todo_items');

    final failing = TodoRepositoryImpl(
      db: db,
      clock: clock,
      changeLogDao: const _FailingChangeLogDao(),
    );
    await failing.complete(item.id);
    await failing.softDelete(item.id);

    expect(await db.query('todo_items'), before);
    final reloaded = (await todoRepo.getById(item.id)).valueOrNull!;
    expect(reloaded.isCompleted, isFalse);
    expect(reloaded.isDeleted, isFalse);
  });
}

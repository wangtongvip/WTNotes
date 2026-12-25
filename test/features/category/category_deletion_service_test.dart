import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/category/application/category_deletion_service.dart';
import 'package:wtnotes/features/category/data/category_dao.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  const categoryDao = CategoryDao();
  const todoDao = TodoDao();
  late Database db;
  late TodoRepositoryImpl todos;
  late CategoryDeletionService service;
  late ChangeLogDao changeLogDao;
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    changeLogDao = const ChangeLogDao();
    todos = TodoRepositoryImpl(db: db, clock: clock);
    service = CategoryDeletionService(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<Category> addCategory(String id, {String? name}) async {
    final category = Category(
      id: id,
      name: name ?? id,
      color: 0xFF4A90D9,
      position: 1024,
      createdAt: now,
      updatedAt: now,
    );
    await categoryDao.insertRow(db, category);
    return category;
  }

  Future<TodoItem> addTodo({required String title, String? categoryId}) async =>
      (await todos.create(title: title, categoryId: categoryId)).valueOrNull!;

  Object? errorOf<T>(Result<T> result) =>
      result.fold(onSuccess: (_) => null, onFailure: (e) => e);

  group('listOccupied', () {
    test('返回未完成、已完成与回收站中的事项，不含其他分类', () async {
      await addCategory('c1');
      final active = await addTodo(title: 'A', categoryId: 'c1');
      final done = await addTodo(title: 'B', categoryId: 'c1');
      await todos.complete(done.id);
      final trashed = await addTodo(title: 'C', categoryId: 'c1');
      await todos.softDelete(trashed.id);
      await addTodo(title: 'D', categoryId: 'c2');
      await addTodo(title: 'E');

      final list = (await service.listOccupied('c1')).valueOrNull!;

      expect(list.map((e) => e.id).toSet(), {active.id, done.id, trashed.id});
    });

    test('无占用时返回空列表', () async {
      await addCategory('c1');
      await addTodo(title: 'A', categoryId: 'c2');

      expect((await service.listOccupied('c1')).valueOrNull!, isEmpty);
    });

    test('分类不存在时返回 NotFoundException', () async {
      expect(
        errorOf(await service.listOccupied('missing')),
        isA<NotFoundException>(),
      );
    });

    test('分类已删除时返回 NotFoundException', () async {
      await addCategory('c1');
      await categoryDao.softDeleteRow(db, id: 'c1', at: now);

      expect(
        errorOf(await service.listOccupied('c1')),
        isA<NotFoundException>(),
      );
    });
  });

  group('deleteWithReassignment', () {
    test('按 assignments 改派、软删除分类并记变更日志', () async {
      await addCategory('c1', name: '工作');
      await addCategory('c2', name: '生活');
      final a = await addTodo(title: 'A', categoryId: 'c1');
      final b = await addTodo(title: 'B', categoryId: 'c1');
      final c = await addTodo(title: 'C', categoryId: 'c1');

      final at = now.add(const Duration(hours: 1));
      final result =
          await CategoryDeletionService(
            db: db,
            clock: FixedClock(at),
          ).deleteWithReassignment(
            categoryId: 'c1',
            assignments: {a.id: 'c2', b.id: null, c.id: 'c2'},
          );

      expect(result.isSuccess, isTrue);
      expect((await todoDao.findById(db, a.id))!.categoryId, 'c2');
      expect((await todoDao.findById(db, b.id))!.categoryId, isNull);
      expect((await todoDao.findById(db, c.id))!.categoryId, 'c2');
      expect((await todoDao.findById(db, a.id))!.updatedAt, at);
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isTrue);

      final logs = await changeLogDao.listAll(db);
      final todoUpdates = logs
          .where(
            (e) => e.entity == ChangeEntity.todo && e.op == ChangeOp.update,
          )
          .map((e) => e.entityId)
          .toSet();
      expect(todoUpdates, {a.id, b.id, c.id});
      expect(logs.last.entity, ChangeEntity.category);
      expect(logs.last.entityId, 'c1');
      expect(logs.last.op, ChangeOp.delete);
    });

    test('缺少某个占用事项的 id 时失败且不改动任何数据', () async {
      await addCategory('c1');
      await addCategory('c2');
      final a = await addTodo(title: 'A', categoryId: 'c1');
      final b = await addTodo(title: 'B', categoryId: 'c1');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: {a.id: 'c2'},
      );

      expect(errorOf(result), isA<InvalidArgumentException>());
      expect((await todoDao.findById(db, a.id))!.categoryId, 'c1');
      expect((await todoDao.findById(db, b.id))!.categoryId, 'c1');
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isFalse);
    });

    test('assignments 含不属于该分类的 id 时失败且不改动任何数据', () async {
      await addCategory('c1');
      await addCategory('c2');
      final a = await addTodo(title: 'A', categoryId: 'c1');
      final other = await addTodo(title: 'X', categoryId: 'c2');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: {a.id: 'c2', other.id: null},
      );

      expect(errorOf(result), isA<InvalidArgumentException>());
      expect((await todoDao.findById(db, a.id))!.categoryId, 'c1');
      expect((await todoDao.findById(db, other.id))!.categoryId, 'c2');
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isFalse);
    });

    test('目标分类为待删除分类自身时失败', () async {
      await addCategory('c1');
      final a = await addTodo(title: 'A', categoryId: 'c1');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: {a.id: 'c1'},
      );

      expect(errorOf(result), isA<InvalidArgumentException>());
      expect((await todoDao.findById(db, a.id))!.categoryId, 'c1');
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isFalse);
    });

    test('目标分类不存在时返回 NotFoundException', () async {
      await addCategory('c1');
      final a = await addTodo(title: 'A', categoryId: 'c1');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: {a.id: 'missing'},
      );

      expect(errorOf(result), isA<NotFoundException>());
      expect((await todoDao.findById(db, a.id))!.categoryId, 'c1');
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isFalse);
    });

    test('目标分类已删除时返回 NotFoundException', () async {
      await addCategory('c1');
      await addCategory('c2');
      await categoryDao.softDeleteRow(db, id: 'c2', at: now);
      final a = await addTodo(title: 'A', categoryId: 'c1');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: {a.id: 'c2'},
      );

      expect(errorOf(result), isA<NotFoundException>());
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isFalse);
    });

    test('无占用事项时传空 assignments 也能软删除分类', () async {
      await addCategory('c1');
      await addTodo(title: 'A', categoryId: 'c2');

      final result = await service.deleteWithReassignment(
        categoryId: 'c1',
        assignments: const {},
      );

      expect(result.isSuccess, isTrue);
      expect((await categoryDao.findById(db, 'c1'))!.isDeleted, isTrue);
    });

    test('分类不存在时返回 NotFoundException', () async {
      final result = await service.deleteWithReassignment(
        categoryId: 'missing',
        assignments: const {},
      );

      expect(errorOf(result), isA<NotFoundException>());
    });
  });
}

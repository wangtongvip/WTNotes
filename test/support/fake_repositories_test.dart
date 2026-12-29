import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

import 'fake_category_deletion.dart';
import 'fake_repositories.dart';

void main() {
  Object? errorOf<T>(Result<T> result) =>
      result.fold(onSuccess: (_) => null, onFailure: (e) => e);

  Future<TodoItem> create(
    FakeTodoRepository repo,
    String title, {
    String? categoryId,
  }) async =>
      (await repo.create(title: title, categoryId: categoryId)).valueOrNull!;

  group('FakeTodoRepository 已完成排序', () {
    test('complete 追加 completedPosition，新完成在前，reopen 清空', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      final b = await create(repo, 'B');
      await repo.complete(a.id);
      await repo.complete(b.id);

      final list = (await repo.listCompleted()).valueOrNull!;
      expect(list.map((e) => e.title), ['B', 'A']);
      expect(list.map((e) => e.completedPosition), [2048, 1024]);

      final reopened = (await repo.reopen(a.id)).valueOrNull!;
      expect(reopened.completedPosition, isNull);
    });

    test('moveCompleted 调整已完成顺序且不影响活跃 position', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      final b = await create(repo, 'B');
      final c = await create(repo, 'C');
      await repo.complete(a.id);
      await repo.complete(b.id);
      await repo.complete(c.id);

      expect(
        (await repo.moveCompleted(id: a.id, newIndex: 0)).isSuccess,
        isTrue,
      );
      final completed = (await repo.listCompleted()).valueOrNull!;
      expect(completed.map((e) => e.title), ['A', 'C', 'B']);
      expect(completed.map((e) => e.position), [
        a.position,
        c.position,
        b.position,
      ]);

      final active = await create(repo, 'D');
      expect(
        errorOf(await repo.moveCompleted(id: active.id, newIndex: 0)),
        isA<NotFoundException>(),
      );
      expect(
        errorOf(await repo.moveCompleted(id: a.id, newIndex: 3)),
        isA<InvalidArgumentException>(),
      );
    });
  });

  group('FakeTodoRepository 回收站', () {
    test('listDeleted 只返回已删除事项', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      await create(repo, 'B');
      await repo.softDelete(a.id);

      final list = (await repo.listDeleted()).valueOrNull!;

      expect(list.map((e) => e.id), [a.id]);
    });

    test('restore 保留 position，活跃事项返回 NotFoundException', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      final b = await create(repo, 'B');
      await repo.softDelete(a.id);

      final restored = (await repo.restore(a.id)).valueOrNull!;

      expect(restored.deletedAt, isNull);
      expect(restored.position, a.position);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.id), [
        a.id,
        b.id,
      ]);
      expect(errorOf(await repo.restore(b.id)), isA<NotFoundException>());
    });

    test('purge 物理移除，活跃事项返回 NotFoundException', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      final b = await create(repo, 'B');
      await repo.softDelete(a.id);

      expect(errorOf(await repo.purge(b.id)), isA<NotFoundException>());
      expect((await repo.purge(a.id)).isSuccess, isTrue);
      expect(repo.items.map((e) => e.id), [b.id]);
    });

    test('purgeAll 只清空回收站', () async {
      final repo = FakeTodoRepository();
      final a = await create(repo, 'A');
      final b = await create(repo, 'B');
      await repo.softDelete(a.id);
      await repo.softDelete(b.id);
      final c = await create(repo, 'C');

      expect((await repo.purgeAll()).isSuccess, isTrue);
      expect(repo.items.map((e) => e.id), [c.id]);
    });
  });

  group('FakeCategoryDeletion', () {
    test('listOccupied 含已完成与回收站事项', () async {
      final todos = FakeTodoRepository();
      final categories = FakeCategoryRepository();
      final work = (await categories.create(
        name: '工作',
        color: 0xFF4A90D9,
      )).valueOrNull!;

      final a = await create(todos, 'A', categoryId: work.id);
      final b = await create(todos, 'B', categoryId: work.id);
      await todos.complete(b.id);
      final c = await create(todos, 'C', categoryId: work.id);
      await todos.softDelete(c.id);
      await create(todos, 'D');

      final service = FakeCategoryDeletion(
        todos: todos,
        categories: categories,
      );
      final list = (await service.listOccupied(work.id)).valueOrNull!;

      expect(list.map((e) => e.id).toSet(), {a.id, b.id, c.id});
    });

    test('listOccupied 分类不存在时返回 NotFoundException', () async {
      final service = FakeCategoryDeletion(
        todos: FakeTodoRepository(),
        categories: FakeCategoryRepository(),
      );

      expect(
        errorOf(await service.listOccupied('missing')),
        isA<NotFoundException>(),
      );
    });

    test('deleteWithReassignment 改派事项并软删除分类', () async {
      final todos = FakeTodoRepository();
      final categories = FakeCategoryRepository();
      final work = (await categories.create(
        name: '工作',
        color: 0xFF4A90D9,
      )).valueOrNull!;
      final life = (await categories.create(
        name: '生活',
        color: 0xFF7ED321,
      )).valueOrNull!;
      final a = await create(todos, 'A', categoryId: work.id);
      final b = await create(todos, 'B', categoryId: work.id);

      final service = FakeCategoryDeletion(
        todos: todos,
        categories: categories,
      );
      final result = await service.deleteWithReassignment(
        categoryId: work.id,
        assignments: {a.id: life.id, b.id: null},
      );

      expect(result.isSuccess, isTrue);
      expect(todos.items.firstWhere((e) => e.id == a.id).categoryId, life.id);
      expect(todos.items.firstWhere((e) => e.id == b.id).categoryId, isNull);
      expect(
        categories.all.firstWhere((c) => c.id == work.id).isDeleted,
        isTrue,
      );
    });

    test('缺少去向时失败且不改动数据', () async {
      final todos = FakeTodoRepository();
      final categories = FakeCategoryRepository();
      final work = (await categories.create(
        name: '工作',
        color: 0xFF4A90D9,
      )).valueOrNull!;
      final life = (await categories.create(
        name: '生活',
        color: 0xFF7ED321,
      )).valueOrNull!;
      final a = await create(todos, 'A', categoryId: work.id);
      final b = await create(todos, 'B', categoryId: work.id);

      final service = FakeCategoryDeletion(
        todos: todos,
        categories: categories,
      );
      final result = await service.deleteWithReassignment(
        categoryId: work.id,
        assignments: {a.id: life.id},
      );

      expect(errorOf(result), isA<InvalidArgumentException>());
      expect(todos.items.firstWhere((e) => e.id == b.id).categoryId, work.id);
      expect(
        categories.all.firstWhere((c) => c.id == work.id).isDeleted,
        isFalse,
      );
    });

    test('目标分类为待删除分类自身时失败', () async {
      final todos = FakeTodoRepository();
      final categories = FakeCategoryRepository();
      final work = (await categories.create(
        name: '工作',
        color: 0xFF4A90D9,
      )).valueOrNull!;
      final a = await create(todos, 'A', categoryId: work.id);

      final service = FakeCategoryDeletion(
        todos: todos,
        categories: categories,
      );
      final result = await service.deleteWithReassignment(
        categoryId: work.id,
        assignments: {a.id: work.id},
      );

      expect(errorOf(result), isA<InvalidArgumentException>());
      expect(
        categories.all.firstWhere((c) => c.id == work.id).isDeleted,
        isFalse,
      );
    });
  });
}

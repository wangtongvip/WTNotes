import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category_deletion.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

import 'fake_repositories.dart';

/// 内存版分类删除服务，语义与真实实现对齐，供 widget 测试使用。
class FakeCategoryDeletion implements CategoryDeletion {
  FakeCategoryDeletion({required this.todos, required this.categories});

  final FakeTodoRepository todos;
  final FakeCategoryRepository categories;

  @override
  Future<Result<List<TodoItem>>> listOccupied(String categoryId) async {
    if (!_exists(categoryId)) {
      return Failure(NotFoundException('分类不存在: $categoryId'));
    }
    return Success(
      todos.items.where((e) => e.categoryId == categoryId).toList(),
    );
  }

  @override
  Future<Result<void>> deleteWithReassignment({
    required String categoryId,
    required Map<String, String?> assignments,
  }) async {
    if (!_exists(categoryId)) {
      return Failure(NotFoundException('分类不存在: $categoryId'));
    }

    final occupied = todos.items
        .where((e) => e.categoryId == categoryId)
        .map((e) => e.id)
        .toSet();

    if (assignments.keys.any((id) => !occupied.contains(id))) {
      return const Failure(InvalidArgumentException('事项不属于该分类'));
    }
    if (occupied.any((id) => !assignments.containsKey(id))) {
      return const Failure(InvalidArgumentException('缺少事项的分类去向'));
    }

    for (final target in assignments.values.whereType<String>().toSet()) {
      if (target == categoryId) {
        return const Failure(InvalidArgumentException('不能把事项改派到待删除的分类'));
      }
      if (!_exists(target)) {
        return Failure(NotFoundException('目标分类不存在: $target'));
      }
    }

    for (final entry in assignments.entries) {
      todos.reassign(entry.key, entry.value);
    }
    return categories.softDelete(categoryId);
  }

  bool _exists(String categoryId) =>
      categories.all.any((c) => c.id == categoryId && !c.isDeleted);
}

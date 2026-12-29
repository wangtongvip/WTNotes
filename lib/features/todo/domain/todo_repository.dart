import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 待办事项仓储接口。UI 与用例只依赖此接口，不感知存储实现。
abstract interface class TodoRepository {
  /// 未完成事项，按 position 升序。[categoryId] 与 [keyword] 均为可选过滤条件。
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  });

  /// 已完成事项，按完成时间降序。
  Future<Result<List<TodoItem>>> listCompleted({
    String? categoryId,
    String? keyword,
  });

  Future<Result<TodoItem>> getById(String id);

  /// 新增事项，position 追加到活跃列表末尾。
  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
  });

  /// 更新标题、备注、截止日期、分类。[item] 的 updatedAt 由实现覆盖为当前时间。
  Future<Result<TodoItem>> update(TodoItem item);

  Future<Result<TodoItem>> complete(String id);

  /// 撤销完成，事项回到原 position。
  Future<Result<TodoItem>> reopen(String id);

  Future<Result<void>> softDelete(String id);

  /// 软删除全部已完成事项。
  Future<Result<void>> clearCompleted();

  /// 回收站事项，按删除时间降序。支持分类与关键字过滤。
  Future<Result<List<TodoItem>>> listDeleted({
    String? categoryId,
    String? keyword,
  });

  /// 从回收站恢复到原 position 与删除前的状态。事项不在回收站时返回 NotFoundException。
  Future<Result<TodoItem>> restore(String id);

  /// 彻底删除一条回收站事项。事项不在回收站时返回 NotFoundException。
  Future<Result<void>> purge(String id);

  /// 清空回收站。活跃事项不受影响。
  Future<Result<void>> purgeAll();

  /// 在完整活跃列表中把 [id] 移动到 [newIndex] 位置。
  Future<Result<void>> moveActive({required String id, required int newIndex});

  /// 在完整已完成列表中把 [id] 移动到 [newIndex] 位置。
  Future<Result<void>> moveCompleted({
    required String id,
    required int newIndex,
  });
}

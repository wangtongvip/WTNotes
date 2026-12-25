import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';

/// 条目提醒仓储接口。每条事项最多一条未删除的提醒。
abstract interface class ItemReminderRepository {
  /// 全部未删除提醒，键为 todoId。供列表渲染标签使用。
  Future<Result<Map<String, ItemReminder>>> listAll();

  /// 待办状态事项的未删除提醒，供调度使用。
  Future<Result<List<ItemReminder>>> listForActiveTodos();

  /// 某条事项的未删除提醒，不存在时返回 null。
  Future<Result<ItemReminder?>> findByTodoId(String todoId);

  /// 保存某条事项的提醒：新增或覆盖。
  ///
  /// 内容与现有提醒完全相同时不做任何写入，直接返回现有提醒。
  Future<Result<ItemReminder>> save({
    required String todoId,
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  });

  /// 取消某条事项的提醒（软删除）。没有提醒时视为成功。
  Future<Result<void>> removeForTodo(String todoId);
}

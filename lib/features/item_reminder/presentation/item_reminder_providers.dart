import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_repository.dart';
import 'package:wtnotes/features/item_reminder/presentation/reminder_draft.dart';
import 'package:wtnotes/features/reminder/presentation/reminder_providers.dart';

/// 全部未删除的条目提醒，键为 todoId。供列表渲染标签与编辑器回填使用。
final itemRemindersProvider = FutureProvider<Map<String, ItemReminder>>((
  ref,
) async {
  final repo = await ref.watch(itemReminderRepositoryProvider.future);
  return _unwrap(await repo.listAll());
});

/// 条目提醒写操作。成功后统一刷新标签并重排通知。
class ItemReminderActions {
  const ItemReminderActions(this.ref);

  final WidgetRef ref;

  /// 按草稿新增或覆盖某条事项的提醒。
  Future<Result<ItemReminder>> save(String todoId, ReminderDraft draft) =>
      switch (draft) {
        OnceReminderDraft(:final at) => _run(
          (repo) => repo.save(
            todoId: todoId,
            mode: ItemReminderMode.once,
            at: at,
            hour: at.hour,
            minute: at.minute,
          ),
        ),
        WeeklyReminderDraft(:final weekdays, :final hour, :final minute) =>
          _run(
            (repo) => repo.save(
              todoId: todoId,
              mode: ItemReminderMode.weekly,
              weekdays: weekdays,
              hour: hour,
              minute: minute,
            ),
          ),
      };

  /// 取消某条事项的提醒。没有提醒时视为成功。
  Future<Result<void>> remove(String todoId) =>
      _run((repo) => repo.removeForTodo(todoId));

  Future<Result<T>> _run<T>(
    Future<Result<T>> Function(ItemReminderRepository) action,
  ) async {
    final repo = await ref.read(itemReminderRepositoryProvider.future);
    final result = await action(repo);
    if (result.isSuccess) {
      ref.invalidate(itemRemindersProvider);
      ref.read(reminderSyncProvider.notifier).request();
    }
    return result;
  }
}

T _unwrap<T>(Result<T> result) =>
    result.fold(onSuccess: (value) => value, onFailure: (error) => throw error);

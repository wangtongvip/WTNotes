import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/backup/data/backup_service.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/reminder/presentation/reminder_providers.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/widget/presentation/widget_providers.dart';

/// 分类写操作入口。
class CategoryActions {
  const CategoryActions(this.ref);

  final WidgetRef ref;

  Future<Result<Category>> create({required String name, required int color}) =>
      _run((repo) => repo.create(name: name, color: color));

  Future<Result<Category>> update(Category category) =>
      _run((repo) => repo.update(category));

  /// 占用 [categoryId] 的全部事项，含未完成、已完成与回收站。
  Future<Result<List<TodoItem>>> occupied(String categoryId) async {
    final service = await ref.read(categoryDeletionProvider.future);
    return service.listOccupied(categoryId);
  }

  /// 在同一事务内改派事项并软删除分类。
  Future<Result<void>> removeWithReassignment({
    required String categoryId,
    required Map<String, String?> assignments,
  }) async {
    final service = await ref.read(categoryDeletionProvider.future);
    final result = await service.deleteWithReassignment(
      categoryId: categoryId,
      assignments: assignments,
    );
    if (result.isSuccess) {
      ref.invalidate(categoriesProvider);
      invalidateTodoData(ref);
      ref.read(widgetSyncProvider.notifier).request();
    }
    return result;
  }

  Future<Result<T>> _run<T>(
    Future<Result<T>> Function(CategoryRepository) action,
  ) async {
    final repo = await ref.read(categoryRepositoryProvider.future);
    final result = await action(repo);
    if (result.isSuccess) {
      ref.invalidate(categoriesProvider);
      invalidateTodoData(ref);
      ref.read(widgetSyncProvider.notifier).request();
    }
    return result;
  }
}

/// 备份导出与导入。
class BackupActions {
  const BackupActions(this.ref);

  final WidgetRef ref;

  static const XTypeGroup _jsonGroup = XTypeGroup(
    label: 'JSON',
    extensions: ['json'],
  );

  /// 导出到用户选择的位置，返回写入的路径；用户取消时返回 `null`。
  Future<Result<String?>> exportToFile() async {
    final service = await ref.read(backupServiceProvider.future);
    final exported = await service.exportJson();
    if (exported case Failure<String>(:final error)) return Failure(error);
    final text = exported.valueOrNull!;

    try {
      final location = await getSaveLocation(
        suggestedName: 'wtnotes-backup-${_stamp()}.json',
        acceptedTypeGroups: const [_jsonGroup],
      );
      if (location == null) return const Success(null);
      await File(location.path).writeAsString(text);
      return Success(location.path);
    } catch (error) {
      return Failure(error);
    }
  }

  /// 从用户选择的文件导入；用户取消时返回 `null`。
  ///
  /// 校验失败时数据库完全不变，UI 只需提示错误。
  Future<Result<BackupImportReport?>> importFromFile() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_jsonGroup]);
      if (file == null) return const Success(null);
      final text = await file.readAsString();

      final service = await ref.read(backupServiceProvider.future);
      final imported = await service.importJson(text);
      if (imported case Failure<BackupImportReport>(:final error)) {
        return Failure(error);
      }
      _refreshAfterImport();
      return Success(imported.valueOrNull);
    } catch (error) {
      return Failure(error);
    }
  }

  void _refreshAfterImport() {
    invalidateTodoData(ref);
    ref.invalidate(categoriesProvider);
    ref.invalidate(reminderSchedulesProvider);
    ref.invalidate(remindersEnabledProvider);
    ref.read(reminderSyncProvider.notifier).request();
    ref.read(widgetSyncProvider.notifier).request();
  }

  static String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}';
  }
}

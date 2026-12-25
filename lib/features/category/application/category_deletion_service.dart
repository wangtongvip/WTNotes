import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/data/category_dao.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/category/domain/category_deletion.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 删除分类前的占用清单与原子改派。
///
/// 删除分类会同时改动分类与事项两个实体，任何单一仓储都装不下，
/// 因此由本服务独占事务：校验全部通过才写数据，任一条不满足即整体失败。
class CategoryDeletionService implements CategoryDeletion {
  CategoryDeletionService({
    required this.db,
    required this.clock,
    this.categoryDao = const CategoryDao(),
    this.todoDao = const TodoDao(),
    this.changeLogDao = const ChangeLogDao(),
  });

  final Database db;
  final Clock clock;
  final CategoryDao categoryDao;
  final TodoDao todoDao;
  final ChangeLogDao changeLogDao;

  /// 占用 [categoryId] 的全部事项，含未完成、已完成与回收站。
  ///
  /// 分类不存在或已删除时返回 [NotFoundException]。
  @override
  Future<Result<List<TodoItem>>> listOccupied(String categoryId) =>
      _guard(() async {
        await _requireCategory(db, categoryId);
        return todoDao.queryByCategory(db, categoryId);
      });

  /// 在同一事务内改派事项并软删除分类。
  ///
  /// [assignments] 必须**恰好**覆盖当前占用该分类的全部事项 id：
  /// 键为事项 id，值为目标分类 id，`null` 表示改为无分类。
  ///
  /// - 出现不属于该分类的 id → [InvalidArgumentException]
  /// - 缺少任一占用事项的 id → [InvalidArgumentException]
  /// - 目标分类就是待删除的分类 → [InvalidArgumentException]
  /// - 目标分类不存在或已删除 → [NotFoundException]
  @override
  Future<Result<void>> deleteWithReassignment({
    required String categoryId,
    required Map<String, String?> assignments,
  }) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      await _requireCategory(txn, categoryId);

      final occupied = await todoDao.queryByCategory(txn, categoryId);
      final occupiedIds = {for (final item in occupied) item.id};

      final foreign = assignments.keys
          .where((id) => !occupiedIds.contains(id))
          .toList();
      if (foreign.isNotEmpty) {
        throw InvalidArgumentException('事项不属于该分类: ${foreign.join(', ')}');
      }

      final missing = occupiedIds
          .where((id) => !assignments.containsKey(id))
          .toList();
      if (missing.isNotEmpty) {
        throw InvalidArgumentException('缺少事项的分类去向: ${missing.join(', ')}');
      }

      // 目标分类去重后先整体校验，避免写到一半才发现目标无效。
      final targets = assignments.values.whereType<String>().toSet();
      for (final target in targets) {
        if (target == categoryId) {
          throw InvalidArgumentException('不能把事项改派到待删除的分类: $target');
        }
        final category = await categoryDao.findById(txn, target);
        if (category == null || category.isDeleted) {
          throw NotFoundException('目标分类不存在: $target');
        }
      }

      for (final entry in assignments.entries) {
        await todoDao.reassignCategory(
          txn,
          id: entry.key,
          categoryId: entry.value,
          at: now,
        );
        await changeLogDao.append(
          txn,
          entity: ChangeEntity.todo,
          entityId: entry.key,
          op: ChangeOp.update,
          updatedAt: now,
        );
      }

      await categoryDao.softDeleteRow(txn, id: categoryId, at: now);
      await changeLogDao.append(
        txn,
        entity: ChangeEntity.category,
        entityId: categoryId,
        op: ChangeOp.delete,
        updatedAt: now,
      );
    });
  });

  Future<Category> _requireCategory(
    DatabaseExecutor executor,
    String id,
  ) async {
    final existing = await categoryDao.findById(executor, id);
    if (existing == null || existing.isDeleted) {
      throw NotFoundException('分类不存在: $id');
    }
    return existing;
  }

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

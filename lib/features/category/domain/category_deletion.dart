import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 删除分类前的占用清单与原子改派。
///
/// 删除分类会同时改动分类与事项两个实体，任何单一仓储都装不下，
/// 因此单独抽出这个接口，由应用层服务独占事务实现。
abstract interface class CategoryDeletion {
  /// 占用 [categoryId] 的全部事项，含未完成、已完成与回收站。
  ///
  /// 分类不存在或已删除时返回 [NotFoundException]。
  Future<Result<List<TodoItem>>> listOccupied(String categoryId);

  /// 在同一事务内改派事项并软删除分类。
  ///
  /// [assignments] 必须**恰好**覆盖当前占用该分类的全部事项 id：
  /// 键为事项 id，值为目标分类 id，`null` 表示改为无分类。
  /// 任一条校验不满足即整体失败，不改动任何数据。
  Future<Result<void>> deleteWithReassignment({
    required String categoryId,
    required Map<String, String?> assignments,
  });
}

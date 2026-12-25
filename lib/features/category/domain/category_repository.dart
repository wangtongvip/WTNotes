import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category.dart';

/// 分类仓储接口。
abstract interface class CategoryRepository {
  /// 未删除分类，按 position 升序。
  Future<Result<List<Category>>> list();

  Future<Result<Category>> create({required String name, required int color});

  /// 更新名称与颜色。[category] 的 updatedAt 由实现覆盖为当前时间。
  Future<Result<Category>> update(Category category);

  /// 软删除分类，不影响关联的待办事项。
  Future<Result<void>> softDelete(String id);

  /// 写入预设分类；已有未删除分类时不做任何事。
  Future<Result<void>> seedDefaults();
}

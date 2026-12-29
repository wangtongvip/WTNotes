import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/widget/domain/widget_snapshot.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge.dart';

/// 发布用例：读仓储 → 构建快照 → 交给桥接。异常一律包成 [Failure]。
class WidgetPublisher {
  WidgetPublisher({
    required this.todos,
    required this.categories,
    required this.bridge,
    required this.clock,
  });

  final TodoRepository todos;
  final CategoryRepository categories;
  final WidgetBridge bridge;
  final Clock clock;

  /// 发布一版快照，返回写入的条数。
  Future<Result<int>> publish() async {
    try {
      final active = await todos.listActive();
      if (active case Failure(:final error)) return Failure(error);
      final allCategories = await categories.list();
      if (allCategories case Failure(:final error)) return Failure(error);

      final snapshot = WidgetSnapshot.build(
        active: active.valueOrNull!,
        categories: allCategories.valueOrNull!,
        now: clock.now(),
      );
      final published = await bridge.publish(snapshot.encode());
      if (published case Failure(:final error)) return Failure(error);
      return Success(snapshot.items.length);
    } catch (error) {
      return Failure(error);
    }
  }
}

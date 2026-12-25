/// 稀疏排序算法：相邻项之间保留 [gap] 的间隔，插入时取中点，
/// 间隔耗尽时由调用方触发一次整体重排。
class PositionHelper {
  PositionHelper._();

  static const int gap = 1024;

  /// 追加到末尾的 position。
  static int append(int? currentMax) => (currentMax ?? 0) + gap;

  /// 取 [before] 与 [after] 之间的中点。
  ///
  /// [before] 为 null 表示插到最前，[after] 为 null 表示追加。
  /// 间隔不足时返回 null，调用方必须先整体重排。
  static int? between(int? before, int? after) {
    if (before == null && after == null) return gap;
    if (after == null) return before! + gap;
    if (before == null) {
      if (after < 2) return null;
      return after ~/ 2;
    }
    if (after - before < 2) return null;
    return before + (after - before) ~/ 2;
  }

  /// 整体重排后的 position 序列，保持原有顺序。
  static List<int> rebalanced(int count) =>
      List.generate(count, (i) => (i + 1) * gap);
}

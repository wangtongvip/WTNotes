import 'dart:convert';

import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 小组件快照中的单条待办。字段与原生侧解码模型一一对应。
class WidgetSnapshotItem {
  const WidgetSnapshotItem({
    required this.id,
    required this.title,
    required this.categoryName,
    required this.categoryColor,
    required this.dueDate,
    required this.overdue,
  });

  final String id;
  final String title;
  final String? categoryName;

  /// 分类 ARGB 整数；无分类时为 null。
  final int? categoryColor;

  /// `yyyy-MM-dd` 纯日期；无截止日时为 null。
  final String? dueDate;
  final bool overdue;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'categoryName': categoryName,
    'categoryColor': categoryColor,
    'dueDate': dueDate,
    'overdue': overdue,
  };
}

/// 交给原生小组件渲染的只读快照。Flutter 是唯一写入方。
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.totalPending,
    required this.overdueCount,
    required this.items,
  });

  static const int formatVersion = 1;

  final DateTime generatedAt;

  /// 活跃待办总数，可大于 [items] 的长度。
  final int totalPending;

  /// 逾期条数，基于全量活跃待办。
  final int overdueCount;
  final List<WidgetSnapshotItem> items;

  /// 从活跃待办与分类构建快照。纯函数，只读 [now] 与入参。
  static WidgetSnapshot build({
    required List<TodoItem> active,
    required List<Category> categories,
    required DateTime now,
    int limit = 8,
  }) {
    final byId = <String, Category>{
      for (final category in categories)
        if (!category.isDeleted) category.id: category,
    };
    final sorted = [...active]
      ..sort((a, b) {
        final byPosition = a.position.compareTo(b.position);
        if (byPosition != 0) return byPosition;
        final byCreated = a.createdAt.compareTo(b.createdAt);
        return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
      });
    final items = sorted
        .take(limit)
        .map((item) {
          final category = item.categoryId == null
              ? null
              : byId[item.categoryId];
          return WidgetSnapshotItem(
            id: item.id,
            title: item.title,
            categoryName: category?.name,
            categoryColor: category?.color,
            dueDate: item.dueDate == null ? null : _formatDate(item.dueDate!),
            overdue: AppDate.isOverdue(item.dueDate, now),
          );
        })
        .toList(growable: false);

    return WidgetSnapshot(
      generatedAt: now.toUtc(),
      totalPending: active.length,
      overdueCount: active
          .where((item) => AppDate.isOverdue(item.dueDate, now))
          .length,
      items: items,
    );
  }

  Map<String, Object?> toJson() => {
    'version': formatVersion,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'totalPending': totalPending,
    'overdueCount': overdueCount,
    'items': [for (final item in items) item.toJson()],
  };

  /// 紧凑 JSON 字符串，直接交给原生落盘。
  String encode() => jsonEncode(toJson());

  static String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';
import 'package:wtnotes/features/widget/domain/widget_snapshot.dart';

TodoItem item(
  String id, {
  required int position,
  String? title,
  DateTime? dueDate,
  String? categoryId,
}) => TodoItem(
  id: id,
  title: title ?? '待办-$id',
  status: TodoStatus.active,
  position: position,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
  dueDate: dueDate,
  categoryId: categoryId,
);

Category category(
  String id, {
  String name = '工作',
  int color = 0xFF4F46E5,
  DateTime? deletedAt,
}) => Category(
  id: id,
  name: name,
  color: color,
  position: 1,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
  deletedAt: deletedAt,
);

void main() {
  final now = DateTime(2026, 12, 24, 9);

  group('WidgetSnapshot.build', () {
    test('按 position 升序并截断到 limit，统计基于全量', () {
      final active = [
        item('c', position: 300, dueDate: DateTime(2026, 12, 20)),
        item('a', position: 100, dueDate: DateTime(2026, 12, 21)),
        item('b', position: 200, dueDate: DateTime(2026, 12, 24)),
        item('d', position: 400),
        item('e', position: 500, dueDate: DateTime(2026, 12, 23)),
      ];

      final snapshot = WidgetSnapshot.build(
        active: active,
        categories: const [],
        now: now,
        limit: 3,
      );

      expect(snapshot.items.map((e) => e.id), ['a', 'b', 'c']);
      expect(snapshot.totalPending, 5);
      expect(snapshot.overdueCount, 3);
    });

    test('分类映射：正常、已删除分类、无分类', () {
      final snapshot = WidgetSnapshot.build(
        active: [
          item('a', position: 1, categoryId: 'cat-1'),
          item('b', position: 2, categoryId: 'cat-deleted'),
          item('c', position: 3),
        ],
        categories: [
          category('cat-1', name: '工作', color: 0xFF123456),
          category('cat-deleted', deletedAt: DateTime(2026, 12, 2)),
        ],
        now: now,
      );

      expect(snapshot.items[0].categoryName, '工作');
      expect(snapshot.items[0].categoryColor, 0xFF123456);
      expect(snapshot.items[1].categoryName, isNull);
      expect(snapshot.items[1].categoryColor, isNull);
      expect(snapshot.items[2].categoryName, isNull);
      expect(snapshot.items[2].categoryColor, isNull);
    });

    test('日期格式化为补零的 yyyy-MM-dd，并判定逾期', () {
      final snapshot = WidgetSnapshot.build(
        active: [
          item('yesterday', position: 1, dueDate: DateTime(2026, 12, 23)),
          item('today', position: 2, dueDate: DateTime(2026, 12, 24)),
          item('future', position: 3, dueDate: DateTime(2027, 1, 5)),
          item('none', position: 4),
        ],
        categories: const [],
        now: now,
      );

      expect(snapshot.items[0].dueDate, '2026-12-23');
      expect(snapshot.items[0].overdue, isTrue);
      expect(snapshot.items[1].dueDate, '2026-12-24');
      expect(snapshot.items[1].overdue, isFalse);
      expect(snapshot.items[2].dueDate, '2027-01-05');
      expect(snapshot.items[2].overdue, isFalse);
      expect(snapshot.items[3].dueDate, isNull);
      expect(snapshot.items[3].overdue, isFalse);
    });

    test('toJson / encode 输出约定的字段与版本号', () {
      final snapshot = WidgetSnapshot.build(
        active: [item('a', position: 1, title: '提交周报', categoryId: 'cat-1')],
        categories: [category('cat-1', name: '工作', color: 0xFF4F46E5)],
        now: now,
      );
      final json = jsonDecode(snapshot.encode()) as Map<String, dynamic>;

      expect(json['version'], WidgetSnapshot.formatVersion);
      expect(json['version'], 1);
      expect(json['generatedAt'], now.toUtc().toIso8601String());
      expect(json['totalPending'], 1);
      expect(json['overdueCount'], 0);
      final itemJson = (json['items'] as List).single as Map<String, dynamic>;
      expect(itemJson, {
        'id': 'a',
        'title': '提交周报',
        'categoryName': '工作',
        'categoryColor': 0xFF4F46E5,
        'dueDate': null,
        'overdue': false,
      });
    });
  });
}

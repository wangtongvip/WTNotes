import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

TodoItem sample() => TodoItem(
  id: 'id-1',
  title: '写周报',
  note: '周五前',
  status: TodoStatus.active,
  dueDate: DateTime(2026, 12, 25),
  categoryId: 'cat-1',
  position: 1024,
  completedAt: null,
  createdAt: DateTime(2026, 12, 23, 9),
  updatedAt: DateTime(2026, 12, 23, 9),
  deletedAt: null,
);

void main() {
  group('TodoItem 状态', () {
    test('active 状态为未完成', () {
      expect(sample().isCompleted, isFalse);
    });

    test('done 状态为已完成', () {
      expect(sample().copyWith(status: TodoStatus.done).isCompleted, isTrue);
    });

    test('deletedAt 非空即为已删除', () {
      expect(sample().isDeleted, isFalse);
      expect(
        sample().copyWith(deletedAt: DateTime(2026, 12, 24)).isDeleted,
        isTrue,
      );
    });
  });

  group('TodoItem.copyWith', () {
    test('不传参数时字段全部保持', () {
      expect(sample().copyWith(), equals(sample()));
    });

    test('只修改传入的字段', () {
      final updated = sample().copyWith(title: '写月报', position: 2048);
      expect(updated.title, '写月报');
      expect(updated.position, 2048);
      expect(updated.note, '周五前');
      expect(updated.dueDate, DateTime(2026, 12, 25));
    });

    test('显式传 null 可清除 note', () {
      expect(sample().copyWith(note: null).note, isNull);
    });

    test('显式传 null 可清除 dueDate', () {
      expect(sample().copyWith(dueDate: null).dueDate, isNull);
    });

    test('显式传 null 可清除 categoryId', () {
      expect(sample().copyWith(categoryId: null).categoryId, isNull);
    });
  });

  group('TodoItem 相等性', () {
    test('字段相同的两个实例相等且 hashCode 相同', () {
      expect(sample(), equals(sample()));
      expect(sample().hashCode, sample().hashCode);
    });

    test('任一字段不同则不相等', () {
      expect(sample() == sample().copyWith(title: 'x'), isFalse);
    });
  });
}

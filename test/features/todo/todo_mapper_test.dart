import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/todo/data/todo_mapper.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

TodoItem full() => TodoItem(
  id: 't1',
  title: '写周报',
  note: '周五前',
  status: TodoStatus.done,
  dueDate: DateTime(2026, 12, 25),
  categoryId: 'c1',
  position: 2048,
  completedAt: DateTime(2026, 12, 23, 18, 30),
  completedPosition: 4096,
  createdAt: DateTime(2026, 12, 20, 9),
  updatedAt: DateTime(2026, 12, 23, 18, 30),
  deletedAt: DateTime(2026, 12, 24, 8),
);

void main() {
  group('TodoMapper', () {
    test('toRow 后 fromRow 往返得到相等实体', () {
      expect(TodoMapper.fromRow(TodoMapper.toRow(full())), equals(full()));
    });

    test('可空字段为 null 时往返保持 null', () {
      final sparse = TodoItem(
        id: 't2',
        title: '买牛奶',
        status: TodoStatus.active,
        position: 1024,
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
      );
      final row = TodoMapper.toRow(sparse);
      expect(row['note'], isNull);
      expect(row['due_date'], isNull);
      expect(row['category_id'], isNull);
      expect(row['completed_at'], isNull);
      expect(row['completed_position'], isNull);
      expect(row['deleted_at'], isNull);
      expect(TodoMapper.fromRow(row), equals(sparse));
    });

    test('active 落库为 0，done 落库为 1', () {
      expect(TodoMapper.toRow(full())['status'], 1);
      expect(
        TodoMapper.toRow(full().copyWith(status: TodoStatus.active))['status'],
        0,
      );
    });

    test('dueDate 落库为本地零点的时间戳', () {
      final row = TodoMapper.toRow(full());
      expect(row['due_date'], DateTime(2026, 12, 25).millisecondsSinceEpoch);
    });

    test('completedPosition 落库到 completed_position', () {
      expect(TodoMapper.toRow(full())['completed_position'], 4096);
      expect(
        TodoMapper.fromRow(TodoMapper.toRow(full())).completedPosition,
        4096,
      );
    });
  });
}

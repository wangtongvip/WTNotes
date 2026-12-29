import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

/// [TodoItem] 与数据库行之间的映射。
class TodoMapper {
  TodoMapper._();

  static TodoItem fromRow(Map<String, Object?> row) => TodoItem(
    id: row['id']! as String,
    title: row['title']! as String,
    note: row['note'] as String?,
    status: (row['status']! as int) == 1 ? TodoStatus.done : TodoStatus.active,
    dueDate: _toDate(row['due_date']),
    categoryId: row['category_id'] as String?,
    position: row['position']! as int,
    completedAt: _toDate(row['completed_at']),
    completedPosition: row['completed_position'] as int?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
    deletedAt: _toDate(row['deleted_at']),
  );

  static Map<String, Object?> toRow(TodoItem item) => {
    'id': item.id,
    'title': item.title,
    'note': item.note,
    'status': item.status == TodoStatus.done ? 1 : 0,
    'due_date': item.dueDate?.millisecondsSinceEpoch,
    'category_id': item.categoryId,
    'position': item.position,
    'completed_at': item.completedAt?.millisecondsSinceEpoch,
    'completed_position': item.completedPosition,
    'created_at': item.createdAt.millisecondsSinceEpoch,
    'updated_at': item.updatedAt.millisecondsSinceEpoch,
    'deleted_at': item.deletedAt?.millisecondsSinceEpoch,
  };

  static DateTime? _toDate(Object? value) =>
      value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int);
}

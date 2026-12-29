import 'package:wtnotes/features/todo/domain/todo_status.dart';

const Object _unset = Object();

/// 待办事项实体。
///
/// [dueDate] 只精确到日，约定为本地零点；[deletedAt] 非空表示软删除。
class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    required this.status,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.dueDate,
    this.categoryId,
    this.completedAt,
    this.completedPosition,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? note;
  final TodoStatus status;
  final DateTime? dueDate;
  final String? categoryId;
  final int position;
  final DateTime? completedAt;

  /// 已完成列表中的手动排序位置：越大越靠前（降序展示）。
  /// null 表示未手动排序（如旧数据或旧备份），按完成时间倒序兜底。
  final int? completedPosition;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isCompleted => status == TodoStatus.done;

  bool get isDeleted => deletedAt != null;

  /// 复制并修改字段。可空字段传入 `null` 表示显式清除，不传表示保持。
  TodoItem copyWith({
    String? title,
    Object? note = _unset,
    TodoStatus? status,
    Object? dueDate = _unset,
    Object? categoryId = _unset,
    int? position,
    Object? completedAt = _unset,
    Object? completedPosition = _unset,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return TodoItem(
      id: id,
      title: title ?? this.title,
      note: identical(note, _unset) ? this.note : note as String?,
      status: status ?? this.status,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as String?,
      position: position ?? this.position,
      completedAt: identical(completedAt, _unset)
          ? this.completedAt
          : completedAt as DateTime?,
      completedPosition: identical(completedPosition, _unset)
          ? this.completedPosition
          : completedPosition as int?,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TodoItem &&
          other.id == id &&
          other.title == title &&
          other.note == note &&
          other.status == status &&
          other.dueDate == dueDate &&
          other.categoryId == categoryId &&
          other.position == position &&
          other.completedAt == completedAt &&
          other.completedPosition == completedPosition &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    note,
    status,
    dueDate,
    categoryId,
    position,
    completedAt,
    completedPosition,
    createdAt,
    updatedAt,
    deletedAt,
  );
}

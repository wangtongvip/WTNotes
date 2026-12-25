import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';

/// [ItemReminder] 与数据库行之间的映射。
class ItemReminderMapper {
  ItemReminderMapper._();

  static ItemReminder fromRow(Map<String, Object?> row) => ItemReminder(
    id: row['id']! as String,
    todoId: row['todo_id']! as String,
    mode: ItemReminderMode.fromWire(row['mode']! as String),
    at: _toDate(row['at']),
    weekdays: row['weekdays']! as int,
    hour: row['hour']! as int,
    minute: row['minute']! as int,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
    deletedAt: _toDate(row['deleted_at']),
  );

  static Map<String, Object?> toRow(ItemReminder reminder) => {
    'id': reminder.id,
    'todo_id': reminder.todoId,
    'mode': reminder.mode.name,
    'at': reminder.at?.millisecondsSinceEpoch,
    'weekdays': reminder.weekdays,
    'hour': reminder.hour,
    'minute': reminder.minute,
    'created_at': reminder.createdAt.millisecondsSinceEpoch,
    'updated_at': reminder.updatedAt.millisecondsSinceEpoch,
    'deleted_at': reminder.deletedAt?.millisecondsSinceEpoch,
  };

  static DateTime? _toDate(Object? value) =>
      value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int);
}

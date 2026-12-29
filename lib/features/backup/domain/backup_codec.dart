import 'dart:convert';

import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/reminder/data/reminder_mapper.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

/// 备份文件格式不合法。
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => 'BackupFormatException: $message';
}

/// 备份文档：四类实体的完整快照（含软删除记录）。
///
/// 时间字段统一用 epoch 毫秒，避免跨时区导入产生偏移。
class BackupDocument {
  const BackupDocument({
    required this.version,
    required this.exportedAt,
    required this.todos,
    required this.categories,
    required this.reminders,
    this.itemReminders = const [],
  });

  static const String formatId = 'wtnotes-backup';

  /// v2 起包含 [itemReminders]。v1 备份没有该字段，导入时视为空。
  static const int currentVersion = 2;

  final int version;
  final DateTime exportedAt;
  final List<TodoItem> todos;
  final List<Category> categories;
  final List<ReminderSchedule> reminders;
  final List<ItemReminder> itemReminders;

  Map<String, Object?> toJson() => {
    'format': formatId,
    'version': version,
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'todos': [for (final item in todos) _todoToJson(item)],
    'categories': [
      for (final category in categories) _categoryToJson(category),
    ],
    'reminders': [for (final schedule in reminders) _reminderToJson(schedule)],
    'itemReminders': [
      for (final reminder in itemReminders) _itemReminderToJson(reminder),
    ],
  };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// 解析并校验备份文本。
  ///
  /// 任何一处不合法都返回 [Failure]，调用方据此保证「校验失败则完全不改动现有数据」。
  static Result<BackupDocument> decode(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map<String, Object?>) {
        throw const BackupFormatException('备份内容不是 JSON 对象');
      }
      if (decoded['format'] != formatId) {
        throw const BackupFormatException('不是 WTNotes 备份文件');
      }

      final version = decoded['version'];
      if (version is! int) {
        throw const BackupFormatException('缺少版本号');
      }
      if (version > currentVersion) {
        throw BackupFormatException(
          '备份版本 $version 高于当前应用支持的 $currentVersion，请升级后再导入',
        );
      }

      return Success(
        BackupDocument(
          version: version,
          exportedAt: _readExportedAt(decoded['exportedAt']),
          todos: _readList(decoded['todos'], 'todos', _todoFromJson),
          categories: _readList(
            decoded['categories'],
            'categories',
            _categoryFromJson,
          ),
          reminders: _readList(
            decoded['reminders'],
            'reminders',
            _reminderFromJson,
          ),
          itemReminders: _readList(
            decoded['itemReminders'],
            'itemReminders',
            _itemReminderFromJson,
          ),
        ),
      );
    } catch (error) {
      return Failure(error);
    }
  }

  static DateTime _readExportedAt(Object? raw) {
    if (raw is! String) {
      throw const BackupFormatException('缺少导出时间');
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw const BackupFormatException('导出时间格式不合法');
    }
    return parsed;
  }

  static List<T> _readList<T>(
    Object? raw,
    String field,
    T Function(Map<String, Object?>) parse,
  ) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw BackupFormatException('字段 $field 应为数组');
    }
    return [
      for (final entry in raw)
        parse(
          entry is Map<String, Object?>
              ? entry
              : throw BackupFormatException('字段 $field 含非法条目'),
        ),
    ];
  }

  static Map<String, Object?> _todoToJson(TodoItem item) => {
    'id': item.id,
    'title': item.title,
    'note': item.note,
    'status': item.status == TodoStatus.done ? 1 : 0,
    'dueDate': item.dueDate?.millisecondsSinceEpoch,
    'categoryId': item.categoryId,
    'position': item.position,
    'completedAt': item.completedAt?.millisecondsSinceEpoch,
    'completedPosition': item.completedPosition,
    'createdAt': item.createdAt.millisecondsSinceEpoch,
    'updatedAt': item.updatedAt.millisecondsSinceEpoch,
    'deletedAt': item.deletedAt?.millisecondsSinceEpoch,
  };

  static TodoItem _todoFromJson(Map<String, Object?> json) => TodoItem(
    id: _readString(json, 'id'),
    title: _readString(json, 'title'),
    note: json['note'] as String?,
    status: _readInt(json, 'status') == 1 ? TodoStatus.done : TodoStatus.active,
    dueDate: _readNullableDate(json, 'dueDate'),
    categoryId: json['categoryId'] as String?,
    position: _readInt(json, 'position'),
    completedAt: _readNullableDate(json, 'completedAt'),
    completedPosition: _readNullableInt(json, 'completedPosition'),
    createdAt: _readDate(json, 'createdAt'),
    updatedAt: _readDate(json, 'updatedAt'),
    deletedAt: _readNullableDate(json, 'deletedAt'),
  );

  static Map<String, Object?> _categoryToJson(Category category) => {
    'id': category.id,
    'name': category.name,
    'color': category.color,
    'position': category.position,
    'createdAt': category.createdAt.millisecondsSinceEpoch,
    'updatedAt': category.updatedAt.millisecondsSinceEpoch,
    'deletedAt': category.deletedAt?.millisecondsSinceEpoch,
  };

  static Category _categoryFromJson(Map<String, Object?> json) => Category(
    id: _readString(json, 'id'),
    name: _readString(json, 'name'),
    color: _readInt(json, 'color'),
    position: _readInt(json, 'position'),
    createdAt: _readDate(json, 'createdAt'),
    updatedAt: _readDate(json, 'updatedAt'),
    deletedAt: _readNullableDate(json, 'deletedAt'),
  );

  static Map<String, Object?> _reminderToJson(ReminderSchedule schedule) => {
    'id': schedule.id,
    'timeOfDay': schedule.label,
    'enabled': schedule.enabled,
    'createdAt': schedule.createdAt.millisecondsSinceEpoch,
    'updatedAt': schedule.updatedAt.millisecondsSinceEpoch,
    'deletedAt': schedule.deletedAt?.millisecondsSinceEpoch,
  };

  static ReminderSchedule _reminderFromJson(Map<String, Object?> json) {
    final (hour, minute) = ReminderMapper.parseTimeOfDay(
      _readString(json, 'timeOfDay'),
    );
    return ReminderSchedule(
      id: _readString(json, 'id'),
      hour: hour,
      minute: minute,
      enabled: json['enabled'] == true,
      createdAt: _readDate(json, 'createdAt'),
      updatedAt: _readDate(json, 'updatedAt'),
      deletedAt: _readNullableDate(json, 'deletedAt'),
    );
  }

  static Map<String, Object?> _itemReminderToJson(ItemReminder reminder) => {
    'id': reminder.id,
    'todoId': reminder.todoId,
    'mode': reminder.mode.name,
    'at': reminder.at?.millisecondsSinceEpoch,
    'weekdays': reminder.weekdays,
    'hour': reminder.hour,
    'minute': reminder.minute,
    'createdAt': reminder.createdAt.millisecondsSinceEpoch,
    'updatedAt': reminder.updatedAt.millisecondsSinceEpoch,
    'deletedAt': reminder.deletedAt?.millisecondsSinceEpoch,
  };

  static ItemReminder _itemReminderFromJson(Map<String, Object?> json) {
    final modeName = _readString(json, 'mode');
    final ItemReminderMode mode;
    try {
      mode = ItemReminderMode.fromWire(modeName);
    } on StateError {
      throw BackupFormatException('字段 mode 取值不合法: $modeName');
    }

    final hour = _readInt(json, 'hour');
    final minute = _readInt(json, 'minute');
    if (!ItemReminder.isValidTime(hour, minute)) {
      throw const BackupFormatException('字段 hour/minute 不是合法时刻');
    }

    return ItemReminder(
      id: _readString(json, 'id'),
      todoId: _readString(json, 'todoId'),
      mode: mode,
      at: _readNullableDate(json, 'at'),
      weekdays: _readInt(json, 'weekdays'),
      hour: hour,
      minute: minute,
      createdAt: _readDate(json, 'createdAt'),
      updatedAt: _readDate(json, 'updatedAt'),
      deletedAt: _readNullableDate(json, 'deletedAt'),
    );
  }

  static String _readString(Map<String, Object?> json, String field) {
    final value = json[field];
    if (value is! String || value.isEmpty) {
      throw BackupFormatException('字段 $field 缺失或不是非空字符串');
    }
    return value;
  }

  static int _readInt(Map<String, Object?> json, String field) {
    final value = json[field];
    if (value is! int) {
      throw BackupFormatException('字段 $field 缺失或不是整数');
    }
    return value;
  }

  static DateTime _readDate(Map<String, Object?> json, String field) =>
      DateTime.fromMillisecondsSinceEpoch(_readInt(json, field));

  static int? _readNullableInt(Map<String, Object?> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is! int) {
      throw BackupFormatException('字段 $field 应为整数或 null');
    }
    return value;
  }

  static DateTime? _readNullableDate(Map<String, Object?> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is! int) {
      throw BackupFormatException('字段 $field 应为整数或 null');
    }
    return DateTime.fromMillisecondsSinceEpoch(value);
  }
}

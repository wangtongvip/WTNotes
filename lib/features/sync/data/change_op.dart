/// 发生变更的实体类型。
enum ChangeEntity {
  todo,
  category,
  reminder,
  itemReminder;

  static ChangeEntity fromWire(String value) =>
      ChangeEntity.values.firstWhere((e) => e.name == value);
}

/// 变更操作类型。
enum ChangeOp {
  insert,
  update,
  delete;

  static ChangeOp fromWire(String value) =>
      ChangeOp.values.firstWhere((e) => e.name == value);
}

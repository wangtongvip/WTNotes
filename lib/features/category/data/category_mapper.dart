import 'package:wtnotes/features/category/domain/category.dart';

/// [Category] 与数据库行之间的映射。
class CategoryMapper {
  CategoryMapper._();

  static Category fromRow(Map<String, Object?> row) => Category(
    id: row['id']! as String,
    name: row['name']! as String,
    color: row['color']! as int,
    position: row['position']! as int,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
    deletedAt: row['deleted_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row['deleted_at']! as int),
  );

  static Map<String, Object?> toRow(Category category) => {
    'id': category.id,
    'name': category.name,
    'color': category.color,
    'position': category.position,
    'created_at': category.createdAt.millisecondsSinceEpoch,
    'updated_at': category.updatedAt.millisecondsSinceEpoch,
    'deleted_at': category.deletedAt?.millisecondsSinceEpoch,
  };
}

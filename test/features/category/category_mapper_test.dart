import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/data/category_mapper.dart';
import 'package:wtnotes/features/category/domain/category.dart';

void main() {
  group('CategoryMapper', () {
    test('往返得到相等实体', () {
      final category = Category(
        id: 'c1',
        name: '工作',
        color: 0xFF4A90D9,
        position: 1024,
        createdAt: DateTime(2026, 12, 23, 9),
        updatedAt: DateTime(2026, 12, 23, 9),
      );
      expect(
        CategoryMapper.fromRow(CategoryMapper.toRow(category)),
        equals(category),
      );
    });

    test('color 按整数无损往返', () {
      final category = Category(
        id: 'c2',
        name: '学习',
        color: 0xFFF5A623,
        position: 2048,
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
        deletedAt: DateTime(2026, 12, 24),
      );
      final row = CategoryMapper.toRow(category);
      expect(row['color'], 0xFFF5A623);
      expect(row['deleted_at'], DateTime(2026, 12, 24).millisecondsSinceEpoch);
      expect(CategoryMapper.fromRow(row), equals(category));
    });
  });
}

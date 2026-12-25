import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/domain/category.dart';

Category sample() => Category(
  id: 'cat-1',
  name: '工作',
  color: 0xFF4A90D9,
  position: 1024,
  createdAt: DateTime(2026, 12, 23, 9),
  updatedAt: DateTime(2026, 12, 23, 9),
  deletedAt: null,
);

void main() {
  group('Category', () {
    test('deletedAt 为空时未删除', () {
      expect(sample().isDeleted, isFalse);
    });

    test('deletedAt 非空时已删除', () {
      expect(
        sample().copyWith(deletedAt: DateTime(2026, 12, 24)).isDeleted,
        isTrue,
      );
    });

    test('copyWith 不传参数时字段全部保持', () {
      expect(sample().copyWith(), equals(sample()));
    });

    test('copyWith 只修改传入字段', () {
      final updated = sample().copyWith(name: '学习', color: 0xFF7ED321);
      expect(updated.name, '学习');
      expect(updated.color, 0xFF7ED321);
      expect(updated.position, 1024);
    });

    test('字段相同的实例相等', () {
      expect(sample(), equals(sample()));
      expect(sample().hashCode, sample().hashCode);
    });
  });
}

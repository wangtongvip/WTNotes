import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/uuid_v7.dart';

void main() {
  group('UuidV7', () {
    test('格式为 8-4-4-4-12 的小写十六进制', () {
      final id = UuidV7.generate();
      expect(
        id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('版本位为 7', () {
      final id = UuidV7.generate();
      expect(id[14], '7');
    });

    test('变体位落在 8、9、a、b', () {
      for (var i = 0; i < 50; i++) {
        final id = UuidV7.generate();
        expect('89ab'.contains(id[19]), isTrue, reason: 'id=$id');
      }
    });

    test('同一毫秒内生成的 id 字典序递增', () {
      final now = DateTime.utc(2026, 12, 23, 10, 0, 0);
      final ids = List.generate(20, (_) => UuidV7.generate(now: now));
      final sorted = List<String>.from(ids)..sort();
      expect(ids, equals(sorted));
    });

    test('时间更晚的 id 字典序更大', () {
      final earlier = UuidV7.generate(now: DateTime.utc(2026, 1, 1));
      final later = UuidV7.generate(now: DateTime.utc(2026, 12, 23));
      expect(earlier.compareTo(later) < 0, isTrue);
    });

    test('连续生成不重复', () {
      final ids = List.generate(1000, (_) => UuidV7.generate());
      expect(ids.toSet().length, 1000);
    });
  });
}

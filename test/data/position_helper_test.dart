import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/data/position_helper.dart';

void main() {
  group('PositionHelper.append', () {
    test('空列表返回 gap', () {
      expect(PositionHelper.append(null), 1024);
    });

    test('有项时返回最大值加 gap', () {
      expect(PositionHelper.append(1024), 2048);
      expect(PositionHelper.append(5000), 6024);
    });
  });

  group('PositionHelper.between', () {
    test('前后都为空时返回 gap', () {
      expect(PositionHelper.between(null, null), 1024);
    });

    test('after 为空表示追加，返回 before 加 gap', () {
      expect(PositionHelper.between(1024, null), 2048);
    });

    test('before 为空表示插到最前，返回 after 的一半向下取整', () {
      expect(PositionHelper.between(null, 1024), 512);
      expect(PositionHelper.between(null, 3), 1);
    });

    test('两者都有时返回中点向下取整', () {
      expect(PositionHelper.between(1024, 2048), 1536);
      expect(PositionHelper.between(0, 3), 1);
    });

    test('间隔为 1 时返回 null 表示需要重排', () {
      expect(PositionHelper.between(1024, 1025), isNull);
    });

    test('间隔为 2 时仍可取中点', () {
      expect(PositionHelper.between(1024, 1026), 1025);
    });

    test('after 小于等于 before 时返回 null', () {
      expect(PositionHelper.between(2048, 1024), isNull);
      expect(PositionHelper.between(1024, 1024), isNull);
    });

    test('before 为空且 after 为 1 时返回 null', () {
      expect(PositionHelper.between(null, 1), isNull);
    });

    test('before 为空且 after 为 2 时可取中点', () {
      expect(PositionHelper.between(null, 2), 1);
    });
  });

  group('PositionHelper.rebalanced', () {
    test('按 gap 递增生成 position', () {
      expect(PositionHelper.rebalanced(3), [1024, 2048, 3072]);
    });

    test('数量为 0 时返回空列表', () {
      expect(PositionHelper.rebalanced(0), isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/widget/domain/deep_link.dart';

void main() {
  group('parseDeepLink', () {
    test('wtnotes:// 仅打开 App', () {
      expect(parseDeepLink('wtnotes://')?.todoId, isNull);
      expect(parseDeepLink('wtnotes:')?.todoId, isNull);
    });

    test('wtnotes://todo/<id> 解析出事项 id', () {
      expect(parseDeepLink('wtnotes://todo/019b2f5c')?.todoId, '019b2f5c');
    });

    test('非法链接返回 null', () {
      expect(parseDeepLink(''), isNull);
      expect(parseDeepLink('https://example.com/todo/1'), isNull);
      expect(parseDeepLink('wtnotes://other/123'), isNull);
      expect(parseDeepLink('wtnotes://todo'), isNull);
      expect(parseDeepLink('wtnotes://todo/'), isNull);
      expect(parseDeepLink('wtnotes://todo/a/b'), isNull);
      expect(parseDeepLink('wtnotes://something'), isNull);
      expect(parseDeepLink('wtnotes://todo/id/'), isNull);
      expect(parseDeepLink(':::'), isNull);
    });
  });
}

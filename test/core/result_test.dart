import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/result.dart';

void main() {
  group('Result', () {
    test('Success 携带值并判定为成功', () {
      const result = Success<int>(42);
      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, 42);
    });

    test('Failure 不携带值并判定为失败', () {
      const result = Failure<int>('boom');
      expect(result.isSuccess, isFalse);
      expect(result.valueOrNull, isNull);
    });

    test('fold 在成功时走 onSuccess', () {
      const result = Success<int>(7);
      final out = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (e) => 'err:$e',
      );
      expect(out, 'ok:7');
    });

    test('fold 在失败时走 onFailure', () {
      const result = Failure<int>('boom');
      final out = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (e) => 'err:$e',
      );
      expect(out, 'err:boom');
    });
  });
}

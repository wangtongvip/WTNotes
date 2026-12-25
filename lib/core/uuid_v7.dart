import 'dart:math';
import 'dart:typed_data';

/// UUID v7 生成器（RFC 9562）。
///
/// 时间戳占前 48 位；同一毫秒内用 12 位单调计数器占据 rand_a，
/// 保证同毫秒内多次生成仍然字典序递增（RFC 9562 定义的 method 2）。
class UuidV7 {
  UuidV7._();

  static final Random _random = Random.secure();
  static int _lastMs = -1;
  static int _counter = 0;

  /// 生成一个 UUID v7 字符串。
  ///
  /// [now] 仅用于测试注入，默认取当前时间。
  static String generate({DateTime? now}) {
    final ms = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;

    if (ms == _lastMs) {
      _counter = (_counter + 1) & 0x0fff;
    } else {
      _lastMs = ms;
      _counter = 0;
    }

    final bytes = Uint8List(16);

    // 48 位时间戳，大端序
    bytes[0] = (ms >> 40) & 0xff;
    bytes[1] = (ms >> 32) & 0xff;
    bytes[2] = (ms >> 24) & 0xff;
    bytes[3] = (ms >> 16) & 0xff;
    bytes[4] = (ms >> 8) & 0xff;
    bytes[5] = ms & 0xff;

    // 12 位单调计数器写入 rand_a，高 4 位与版本位合并
    bytes[6] = 0x70 | ((_counter >> 8) & 0x0f);
    bytes[7] = _counter & 0xff;

    // 其余 8 字节随机
    for (var i = 8; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }

    // 变体位：第 9 字节高 2 位 = 10
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}

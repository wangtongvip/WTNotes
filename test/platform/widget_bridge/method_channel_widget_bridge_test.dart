import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/platform/widget_bridge/method_channel_widget_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel(kWidgetChannelName);
  const events = MethodChannel(kDeepLinkChannelName);

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(events, null);
  });

  test('publish 走对通道、方法名与参数并返回成功', () async {
    MethodCall? captured;
    messenger.setMockMethodCallHandler(methods, (call) async {
      captured = call;
      return null;
    });

    final result = await MethodChannelWidgetBridge().publish('{"version":1}');

    expect(result.isSuccess, isTrue);
    expect(captured?.method, 'publish');
    expect(captured?.arguments, '{"version":1}');
  });

  test('publish 原生报错时返回 Failure', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      throw PlatformException(code: 'publish_failed', message: 'no container');
    });

    final result = await MethodChannelWidgetBridge().publish('{}');

    expect(result, isA<Failure<void>>());
    expect((result as Failure<void>).error, isA<PlatformException>());
  });

  test('publish 原生未实现时返回 Failure', () async {
    final result = await MethodChannelWidgetBridge().publish('{}');

    expect(result, isA<Failure<void>>());
    expect((result as Failure<void>).error, isA<MissingPluginException>());
  });

  test('initialLink 返回原生提供的冷启动链接，异常时为 null', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      expect(call.method, 'initialLink');
      return 'wtnotes://todo/abc';
    });
    expect(
      await MethodChannelWidgetBridge().initialLink(),
      'wtnotes://todo/abc',
    );

    messenger.setMockMethodCallHandler(methods, (call) async {
      throw PlatformException(code: 'boom');
    });
    expect(await MethodChannelWidgetBridge().initialLink(), isNull);

    messenger.setMockMethodCallHandler(methods, null);
    expect(await MethodChannelWidgetBridge().initialLink(), isNull);
  });

  test('links 转发原生事件，忽略非字符串事件', () async {
    messenger.setMockMethodCallHandler(events, (call) async => null);

    final received = <String>[];
    final sub = MethodChannelWidgetBridge().links.listen(received.add);
    await Future<void>.delayed(Duration.zero);

    final codec = const StandardMethodCodec();
    Future<void> send(Object? payload) => messenger.handlePlatformMessage(
      kDeepLinkChannelName,
      codec.encodeSuccessEnvelope(payload),
      (_) {},
    );
    await send('wtnotes://todo/a');
    await send(42);
    await send('wtnotes://todo/b');
    await Future<void>.delayed(Duration.zero);

    expect(received, ['wtnotes://todo/a', 'wtnotes://todo/b']);
    await sub.cancel();
  });
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge.dart';

const String kWidgetChannelName = 'com.wtnotes.wtnotes/widget';
const String kDeepLinkChannelName = 'com.wtnotes.wtnotes/links';

/// 唯一的小组件桥接实现，Android 与 macOS 共用同一组通道名。
class MethodChannelWidgetBridge implements WidgetBridge, DeepLinkSource {
  MethodChannelWidgetBridge({MethodChannel? methods, EventChannel? events})
    : _methods = methods ?? const MethodChannel(kWidgetChannelName),
      _events = events ?? const EventChannel(kDeepLinkChannelName);

  final MethodChannel _methods;
  final EventChannel _events;

  Stream<String>? _links;

  @override
  Future<Result<void>> publish(String snapshotJson) async {
    try {
      await _methods.invokeMethod<void>('publish', snapshotJson);
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<String?> initialLink() async {
    try {
      return await _methods.invokeMethod<String>('initialLink');
    } catch (_) {
      // 原生未实现或通道异常时视为没有初始链接。
      return null;
    }
  }

  /// 与 [EventChannel.receiveBroadcastStream] 等价，但激活 / 取消通道失败时静默忽略，
  /// 避免在无原生实现的平台与 widget 测试里经 [FlutterError.reportError] 报错。
  @override
  Stream<String> get links => _links ??= _createLinksStream();

  Stream<String> _createLinksStream() {
    final channel = MethodChannel(_events.name, _events.codec);
    final codec = channel.codec;
    late final StreamController<String> controller;

    void setMessageHandler(Future<ByteData?> Function(ByteData?)? handler) {
      channel.binaryMessenger.setMessageHandler(channel.name, handler);
    }

    controller = StreamController<String>.broadcast(
      onListen: () async {
        setMessageHandler((message) async {
          if (message == null) {
            await controller.close();
            return null;
          }
          try {
            final event = codec.decodeEnvelope(message);
            if (event is String) {
              controller.add(event);
            }
          } on PlatformException {
            // 忽略原生侧发来的错误事件。
          }
          return null;
        });
        try {
          await channel.invokeMethod<void>('listen');
        } catch (_) {
          // 原生未实现事件通道时静默忽略。
        }
      },
      onCancel: () async {
        setMessageHandler(null);
        try {
          await channel.invokeMethod<void>('cancel');
        } catch (_) {
          // 原生未实现事件通道时静默忽略。
        }
      },
    );
    return controller.stream;
  }
}

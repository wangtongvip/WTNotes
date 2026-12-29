import 'dart:async';

import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge.dart';

/// 假的小组件桥接：记录发布的快照、可注入失败、可推送 deep link。
class FakeWidgetBridge implements WidgetBridge, DeepLinkSource {
  FakeWidgetBridge({
    this.initial,
    this.publishFailure,
    this.throwOnPublish = false,
  });

  String? initial;
  Result<void>? publishFailure;
  bool throwOnPublish;

  /// 已发布的快照 JSON，按发布先后排列。
  final List<String> published = [];

  final StreamController<String> _links = StreamController<String>.broadcast();

  @override
  Future<Result<void>> publish(String snapshotJson) async {
    if (throwOnPublish) throw StateError('bridge boom');
    published.add(snapshotJson);
    return publishFailure ?? const Success(null);
  }

  @override
  Future<String?> initialLink() async => initial;

  @override
  Stream<String> get links => _links.stream;

  /// 模拟运行期间收到链接。
  void emitLink(String raw) => _links.add(raw);

  Future<void> dispose() => _links.close();
}

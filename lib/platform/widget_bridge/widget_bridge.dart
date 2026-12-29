import 'package:wtnotes/core/result.dart';

/// 把快照交给原生落盘并触发小组件刷新。
abstract interface class WidgetBridge {
  Future<Result<void>> publish(String snapshotJson);
}

/// deep link 来源：冷启动携带的链接 + 运行期间收到的链接。
abstract interface class DeepLinkSource {
  Future<String?> initialLink();

  Stream<String> get links;
}

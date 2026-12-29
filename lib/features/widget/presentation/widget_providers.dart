import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/widget/application/widget_publisher.dart';
import 'package:wtnotes/features/widget/domain/deep_link.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge_provider.dart';

final widgetPublisherProvider = FutureProvider<WidgetPublisher>((ref) async {
  final todos = await ref.watch(todoRepositoryProvider.future);
  final categories = await ref.watch(categoryRepositoryProvider.future);
  return WidgetPublisher(
    todos: todos,
    categories: categories,
    bridge: ref.watch(widgetBridgeProvider),
    clock: const SystemClock(),
  );
});

/// 把「数据变了」翻译成一次防抖后的小组件快照发布。
///
/// 失败静默降级：state 仅在成功时更新为最近写入的条数。
class WidgetSyncNotifier extends Notifier<int?> {
  Timer? _timer;

  @override
  int? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  /// 防抖发布。连续多次数据变更只会真正发布一次。
  void request({Duration delay = const Duration(milliseconds: 300)}) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(syncNow()));
  }

  /// 立即发布并等待结果。
  Future<void> syncNow() async {
    _timer?.cancel();
    _timer = null;
    if (!ref.mounted) return;
    try {
      final publisher = await ref.read(widgetPublisherProvider.future);
      final result = await publisher.publish();
      if (!ref.mounted) return;
      if (result case Success<int>(:final value)) state = value;
    } catch (_) {
      // 小组件写入失败静默降级，不影响主流程。
    }
  }
}

final widgetSyncProvider = NotifierProvider<WidgetSyncNotifier, int?>(
  WidgetSyncNotifier.new,
);

/// 冷启动时携带的 deep link；没有或原生不可用时为 null。
final initialDeepLinkProvider = FutureProvider<DeepLinkTarget?>((ref) async {
  final raw = await ref.watch(deepLinkSourceProvider).initialLink();
  if (raw == null) return null;
  return parseDeepLink(raw);
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/platform/widget_bridge/method_channel_widget_bridge.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge.dart';

final _methodChannelWidgetBridgeProvider = Provider<MethodChannelWidgetBridge>(
  (ref) => MethodChannelWidgetBridge(),
);

final widgetBridgeProvider = Provider<WidgetBridge>(
  (ref) => ref.watch(_methodChannelWidgetBridgeProvider),
);

final deepLinkSourceProvider = Provider<DeepLinkSource>(
  (ref) => ref.watch(_methodChannelWidgetBridgeProvider),
);

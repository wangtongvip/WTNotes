import 'package:material_ui/material_ui.dart';

/// 统一的轻量提示。写操作的成功与失败都走这里，避免各处重复拼装。
void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message), width: 360));
}

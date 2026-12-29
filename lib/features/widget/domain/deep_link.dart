/// deep link 解析结果。[todoId] 为 null 表示仅打开 App。
class DeepLinkTarget {
  const DeepLinkTarget({this.todoId});

  final String? todoId;
}

/// 解析 `wtnotes://` 链接。非法链接返回 null。
///
/// - `wtnotes://` / `wtnotes:` 仅打开 App
/// - `wtnotes://todo/<id>` 打开对应事项的编辑弹窗
DeepLinkTarget? parseDeepLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'wtnotes') return null;

  if (uri.host.isEmpty) {
    return uri.path.isEmpty || uri.path == '/' ? const DeepLinkTarget() : null;
  }
  if (uri.host == 'todo') {
    final segments = uri.pathSegments;
    if (segments.length == 1 && segments.first.isNotEmpty) {
      return DeepLinkTarget(todoId: segments.first);
    }
  }
  return null;
}

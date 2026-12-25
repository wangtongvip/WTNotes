/// 通知权限状态。
enum NotificationPermission {
  /// 已授权，可以正常排期与展示。
  granted,

  /// 用户拒绝或系统层面关闭，需要引导到系统设置。
  denied,

  /// 当前平台不需要通知权限（如 Windows、Linux）。
  notRequired,
}

/// 通知 slot 分配。
///
/// slot 0 保留给设置里的全局提醒；单条事项的提醒按 todoId 的稳定哈希落在
/// [1, count - 1]。同一 slot 内同一分钟的排期共用一个通知 id，因此只有
/// 「同一分钟 + 同一个 slot」才会相互覆盖。
abstract final class NotificationSlots {
  /// slot 总数（含保留的 slot 0）。
  static const int count = 1001;

  /// 某条事项的固定 slot。同一 todoId 在任何一次重排里都拿到同一个 slot。
  static int forTodo(String todoId) => 1 + _fnv1a(todoId) % (count - 1);

  /// FNV-1a 32 位哈希。乘积最大约 7.2e16，不会溢出 64 位 int。
  static int _fnv1a(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit & 0xFF;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}

/// 一条待触发的本地通知。
class ScheduledNotification {
  const ScheduledNotification({
    required this.at,
    required this.title,
    required this.body,
    this.payload,
    this.slot = 0,
  });

  final DateTime at;
  final String title;
  final String body;
  final String? payload;

  /// 通知 id 的分段。0 为全局提醒，事项提醒见 [NotificationSlots.forTodo]。
  final int slot;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledNotification &&
          other.at == at &&
          other.title == title &&
          other.body == body &&
          other.payload == payload &&
          other.slot == slot;

  @override
  int get hashCode => Object.hash(at, title, body, payload, slot);

  @override
  String toString() => 'ScheduledNotification($at, $title, slot $slot)';
}

/// 本地通知能力接口。平台差异全部收敛在实现里，业务层不感知具体平台。
abstract interface class NotificationService {
  /// 初始化插件与时区。重复调用安全。
  Future<void> initialize();

  /// 当前权限状态。
  Future<NotificationPermission> permissionStatus();

  /// 向用户申请通知权限，返回申请后的状态。
  Future<NotificationPermission> requestPermission();

  /// 打开系统通知设置页。平台不支持时返回 false。
  Future<bool> openSystemSettings();

  /// 用 [notifications] 整体替换已排期的通知。
  ///
  /// 传空列表即取消全部排期。实现必须保证「先清后排」，中途失败不留半截状态。
  Future<void> replaceAll(List<ScheduledNotification> notifications);

  /// 立即展示一条通知，用于验证与调试。
  Future<void> showNow({
    required String title,
    required String body,
    String? payload,
  });

  /// 当前已排期但尚未触发的通知条数。
  Future<int> pendingCount();
}

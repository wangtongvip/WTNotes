import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/reminder/application/reminder_scheduler.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/reminder/presentation/reminder_providers.dart';
import 'package:wtnotes/features/settings/presentation/widgets/settings_card.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/error_text.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';
import 'package:wtnotes/ui/toast.dart';

/// 提醒分组：总开关、权限状态、提醒时间列表与测试通知。
class ReminderSection extends ConsumerWidget {
  const ReminderSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remindersEnabledProvider).value ?? true;
    final schedules =
        ref.watch(reminderSchedulesProvider).value ??
        const <ReminderSchedule>[];
    final permission = ref.watch(notificationPermissionProvider).value;
    final status = ref.watch(reminderSyncProvider);

    return SettingsCard(
      title: '提醒',
      description: '每天在设定时间用系统通知提醒你检查待办清单；单条事项的提醒在编辑事项时单独设置，不受此开关影响',
      trailing: Switch(
        value: enabled,
        onChanged: (value) => ReminderActions(ref).setEnabled(value),
      ),
      children: [
        if (permission == NotificationPermission.denied)
          SettingsRow(
            leading: Icon(
              Icons.notifications_off_outlined,
              size: 18,
              color: context.palette.overdue,
            ),
            label: '未获得系统通知权限',
            description: '没有权限时提醒不会触发',
            trailing: FilledButton.tonal(
              onPressed: () => _requestPermission(context, ref),
              child: const Text('去授权'),
            ),
          ),
        for (final schedule in schedules)
          _ScheduleRow(
            schedule: schedule,
            onEdit: () => _pickTime(context, ref, existing: schedule),
            onToggle: (value) =>
                ReminderActions(ref).update(schedule.copyWith(enabled: value)),
            onDelete: () => _delete(context, ref, schedule),
          ),
        if (schedules.isEmpty)
          const SettingsRow(label: '还没有提醒时间', description: '添加后每天会在该时刻提醒一次'),
        _ActionsRow(
          statusText: _statusText(status),
          onAdd: () => _pickTime(context, ref),
          onTest: () => _sendTest(context, ref),
        ),
      ],
    );
  }

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref, {
    ReminderSchedule? existing,
  }) async {
    final picked = await showTimePicker(
      context: context,
      builder: springScaleIn,
      initialTime: existing == null
          ? const TimeOfDay(hour: 9, minute: 30)
          : TimeOfDay(hour: existing.hour, minute: existing.minute),
      helpText: existing == null ? '添加提醒时间' : '修改提醒时间',
    );
    if (picked == null || !context.mounted) return;

    final actions = ReminderActions(ref);
    final result = existing == null
        ? await actions.create(hour: picked.hour, minute: picked.minute)
        : await actions.update(
            existing.copyWith(hour: picked.hour, minute: picked.minute),
          );
    if (!context.mounted) return;

    showToast(
      context,
      result.fold(
        onSuccess: (_) => existing == null ? '已添加提醒时间' : '已更新提醒时间',
        onFailure: describeError,
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ReminderSchedule schedule,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除提醒时间 ${schedule.label}？',
      message: '该时间的提醒将不再触发。',
      confirmLabel: '删除',
    );
    if (!confirmed || !context.mounted) return;

    final result = await ReminderActions(ref).remove(schedule.id);
    if (!context.mounted) return;
    showToast(
      context,
      result.fold(
        onSuccess: (_) => '已删除 ${schedule.label}',
        onFailure: describeError,
      ),
    );
  }

  Future<void> _requestPermission(BuildContext context, WidgetRef ref) async {
    final permission = await ReminderActions(ref).requestPermission();
    if (!context.mounted) return;
    showToast(
      context,
      permission == NotificationPermission.granted
          ? '已获得通知权限'
          : '未获得通知权限，可在系统设置中手动开启',
    );
  }

  Future<void> _sendTest(BuildContext context, WidgetRef ref) async {
    final result = await ReminderActions(ref).sendTestNotification();
    if (!context.mounted) return;
    showToast(
      context,
      result.fold(onSuccess: (_) => '已发送测试通知', onFailure: describeError),
    );
  }

  String _statusText(ReminderSyncStatus status) {
    if (status.running) return '正在重排…';
    final error = status.error;
    if (error != null) return '排期失败：${describeError(error)}';
    final report = status.report;
    if (report == null) return '尚未排期';
    return switch (report.reason) {
      ReminderSyncReason.scheduled =>
        '已排期未来 ${report.total} 条提醒（统一 ${report.scheduled} + 条目 ${report.itemScheduled}）',
      ReminderSyncReason.disabled =>
        report.itemScheduled > 0
            ? '统一提醒已关闭，条目提醒已排期 ${report.itemScheduled} 条'
            : '统一提醒已关闭',
      ReminderSyncReason.noPermission => '未获得通知权限，暂不提醒',
      ReminderSyncReason.noSchedules =>
        report.itemScheduled > 0
            ? '没有启用中的提醒时间，条目提醒已排期 ${report.itemScheduled} 条'
            : '没有启用中的提醒时间',
    };
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.schedule,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final ReminderSchedule schedule;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s5,
            vertical: AppTokens.s3,
          ),
          child: Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 18,
                color: schedule.enabled ? palette.accent : palette.textFaint,
              ),
              const SizedBox(width: AppTokens.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      schedule.label,
                      style: context.metric.copyWith(
                        fontSize: 19,
                        color: schedule.enabled
                            ? palette.text
                            : palette.textFaint,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      schedule.enabled ? '每天${schedule.periodLabel}' : '已暂停',
                      style: context.caption,
                    ),
                  ],
                ),
              ),
              Switch(value: schedule.enabled, onChanged: onToggle),
              IconButton(
                tooltip: '删除',
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                color: palette.textFaint,
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionsRow extends StatelessWidget {
  const _ActionsRow({
    required this.statusText,
    required this.onAdd,
    required this.onTest,
  });

  final String statusText;
  final VoidCallback onAdd;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppTokens.s5,
      vertical: AppTokens.s3,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppTokens.s2,
          runSpacing: AppTokens.s2,
          children: [
            FilledButton.tonalIcon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加提醒时间'),
            ),
            OutlinedButton.icon(
              onPressed: onTest,
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: const Text('发送测试通知'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.s2),
        Text(statusText, style: context.caption),
      ],
    ),
  );
}

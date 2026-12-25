import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/backup/data/backup_service.dart';
import 'package:wtnotes/features/settings/presentation/settings_providers.dart';
import 'package:wtnotes/features/settings/presentation/widgets/settings_card.dart';
import 'package:wtnotes/ui/error_text.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';
import 'package:wtnotes/ui/toast.dart';

/// 备份分组：导出与导入。
class BackupSection extends ConsumerWidget {
  const BackupSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsCard(
    title: '备份',
    description: '导出为 JSON 文件；导入按修改时间合并，不会删除本地数据',
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s5,
          vertical: AppTokens.s3,
        ),
        child: Wrap(
          spacing: AppTokens.s2,
          runSpacing: AppTokens.s2,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => _export(context, ref),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('导出备份'),
            ),
            OutlinedButton.icon(
              onPressed: () => _import(context, ref),
              icon: const Icon(Icons.upload_rounded, size: 18),
              label: const Text('导入备份'),
            ),
          ],
        ),
      ),
    ],
  );

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final result = await BackupActions(ref).exportToFile();
    if (!context.mounted) return;

    showToast(
      context,
      result.fold(
        onSuccess: (path) => path == null ? '已取消导出' : '已导出到 $path',
        onFailure: describeError,
      ),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入备份？'),
        content: const Text(
          '同一条记录以修改时间较新的一方为准，本地更新的记录会保留。'
          '文件格式不合法时不会改动任何数据。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('选择文件'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final result = await BackupActions(ref).importFromFile();
    if (!context.mounted) return;

    showToast(
      context,
      result.fold(
        onSuccess: (report) =>
            report == null ? '已取消导入' : '导入完成：${report.summary}',
        onFailure: describeError,
      ),
    );
  }
}

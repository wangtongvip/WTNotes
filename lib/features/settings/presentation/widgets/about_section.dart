import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/settings/presentation/widgets/settings_card.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';

/// 关于分组：版本与本地数据概况。
class AboutSection extends ConsumerWidget {
  const AboutSection({super.key});

  static const String appVersion = '1.0.0';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(diagnosticsProvider).value;

    return SettingsCard(
      title: '关于',
      description: 'WTNotes v$appVersion · 数据全部保存在本机',
      children: [
        SettingsRow(label: '数据库文件', description: info?.databasePath ?? '读取中…'),
        SettingsRow(
          label: '数据结构版本',
          description: info == null ? '—' : '${info.schemaVersion}',
        ),
        SettingsRow(
          label: '变更日志',
          description: info == null ? '—' : '${info.logCount} 条',
        ),
        const SettingsRow(label: '数据同步', description: '当前版本仅本地存储，同步接口已预留'),
      ],
    );
  }
}

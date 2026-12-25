import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/settings/presentation/widgets/about_section.dart';
import 'package:wtnotes/features/settings/presentation/widgets/backup_section.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_section.dart';
import 'package:wtnotes/features/settings/presentation/widgets/reminder_section.dart';
import 'package:wtnotes/features/todo/presentation/widgets/section_header.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 设置页：提醒、分类、备份与关于。
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionHeader(eyebrow: '偏好', title: '设置', subtitle: '提醒、分类、备份与关于'),
      const SizedBox(height: AppTokens.s5),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppTokens.s6),
          children: const [
            ReminderSection(),
            SizedBox(height: AppTokens.s4),
            CategorySection(),
            SizedBox(height: AppTokens.s4),
            BackupSection(),
            SizedBox(height: AppTokens.s4),
            AboutSection(),
          ],
        ),
      ),
    ],
  );
}

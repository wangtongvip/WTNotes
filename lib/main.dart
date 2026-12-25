import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/todo_shell_page.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: WTNotesApp()));
}

class WTNotesApp extends ConsumerWidget {
  const WTNotesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'WTNotes',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: ref.watch(themeModeProvider),
    home: const TodoShellPage(),
  );
}

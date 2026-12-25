import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

void main() {
  Future<void> openDialog(
    WidgetTester tester, {
    required ValueChanged<bool> onResult,
    String cancelLabel = '取消',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                onResult(
                  await showConfirmDialog(
                    context,
                    title: '删除「写周报」？',
                    message: '事项会移入回收站，可随时恢复。',
                    confirmLabel: '移入回收站',
                    cancelLabel: cancelLabel,
                  ),
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  testWidgets('展示标题、说明与两个按钮', (tester) async {
    await openDialog(tester, onResult: (_) {});

    expect(find.text('删除「写周报」？'), findsOneWidget);
    expect(find.text('事项会移入回收站，可随时恢复。'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('移入回收站'), findsOneWidget);
  });

  testWidgets('取消返回 false', (tester) async {
    bool? result;
    await openDialog(tester, onResult: (value) => result = value);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(find.text('删除「写周报」？'), findsNothing);
  });

  testWidgets('确认返回 true', (tester) async {
    bool? result;
    await openDialog(tester, onResult: (value) => result = value);

    await tester.tap(find.text('移入回收站'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text('删除「写周报」？'), findsNothing);
  });

  testWidgets('确认按钮使用危险色', (tester) async {
    await openDialog(tester, onResult: (_) {});

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '移入回收站'),
    );
    final palette = AppPalette.light;
    expect(button.style?.backgroundColor?.resolve({}), palette.overdue);
    expect(button.style?.foregroundColor?.resolve({}), palette.onOverdue);
  });

  testWidgets('取消按钮文案可自定义', (tester) async {
    await openDialog(tester, onResult: (_) {}, cancelLabel: '再想想');

    expect(find.text('再想想'), findsOneWidget);
    expect(find.text('取消'), findsNothing);
  });
}

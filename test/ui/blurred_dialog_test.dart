import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_editor_dialog.dart';
import 'package:wtnotes/features/todo/presentation/todo_editor_dialog.dart';
import 'package:wtnotes/ui/blurred_dialog.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

void main() {
  /// 搭一个只放「打开」按钮的宿主，点一下触发 [open]。
  Future<void> openWith(
    WidgetTester tester,
    Future<void> Function(BuildContext context) open,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => open(context),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  testWidgets('弹窗背后铺一层模糊', (tester) async {
    await openWith(tester, (context) async {
      await showBlurredDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('内容')),
      );
    });

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      tester
          .widget<BackdropFilter>(find.byType(BackdropFilter))
          .filter
          .toString(),
      contains('blur'),
    );
  });

  testWidgets('模糊层铺满整个窗口', (tester) async {
    await openWith(tester, (context) async {
      await showBlurredDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('内容')),
      );
    });

    expect(
      tester.getSize(find.byType(BackdropFilter)),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );
  });

  testWidgets('模糊强度保持轻微', (tester) async {
    expect(kDialogBackdropBlurSigma, greaterThan(0));
    expect(kDialogBackdropBlurSigma, lessThanOrEqualTo(6));
  });

  testWidgets('弹窗内容可见并能带回结果', (tester) async {
    String? result;
    await openWith(tester, (context) async {
      result = await showBlurredDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: const Text('内容'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('已确认'),
              child: const Text('确定'),
            ),
          ],
        ),
      );
    });

    expect(find.text('内容'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, '已确认');
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('点击遮罩关闭弹窗', (tester) async {
    String? result = '未关闭';
    await openWith(tester, (context) async {
      result = await showBlurredDialog<String>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('内容')),
      );
    });

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('遮罩保留默认压暗，弹窗不会与背景融为一体', (tester) async {
    await openWith(tester, (context) async {
      await showBlurredDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('内容')),
      );
    });

    // 弹窗没有阴影，全靠遮罩把白色面板从浅色界面里托出来。
    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, isNotNull);
    expect(barrier.color!.a, greaterThan(0));
  });

  testWidgets('弹窗入场带弹簧缩放，结束后停在原尺寸', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showBlurredDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(content: Text('内容')),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pump();

    final scaleFinder = find.byType(ScaleTransition);
    expect(scaleFinder, findsOneWidget);
    expect(
      tester.widget<ScaleTransition>(scaleFinder).scale.value,
      lessThan(1.0),
    );

    await tester.pumpAndSettle();
    expect(tester.widget<ScaleTransition>(scaleFinder).scale.value, 1.0);
  });

  testWidgets('确认弹窗带模糊背景', (tester) async {
    await openWith(tester, (context) async {
      await showConfirmDialog(
        context,
        title: '删除「写周报」？',
        message: '事项会移入回收站。',
        confirmLabel: '移入回收站',
      );
    });

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('事项编辑弹窗带模糊背景', (tester) async {
    await openWith(tester, (context) async {
      await showTodoEditor(context, categories: const []);
    });

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('分类编辑弹窗带模糊背景', (tester) async {
    await openWith(tester, (context) async {
      await showCategoryEditor(context);
    });

    expect(find.byType(BackdropFilter), findsOneWidget);
  });
}

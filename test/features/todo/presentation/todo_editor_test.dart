import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/reminder_draft.dart';
import 'package:wtnotes/features/todo/presentation/todo_editor_dialog.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_chip.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

class _DraftHolder {
  TodoDraft? draft;
}

void main() {
  final noneMode = find.byKey(const ValueKey('reminder-mode-none'));
  final onceMode = find.byKey(const ValueKey('reminder-mode-once'));
  final weeklyMode = find.byKey(const ValueKey('reminder-mode-weekly'));
  final onceDate = find.byKey(const ValueKey('reminder-once-date'));
  final onceTime = find.byKey(const ValueKey('reminder-once-time'));
  final weeklyTime = find.byKey(const ValueKey('reminder-weekly-time'));

  Finder weekday(int day) => find.byKey(ValueKey('reminder-weekday-$day'));

  ItemReminder reminder({
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    int hour = 9,
    int minute = 30,
  }) => ItemReminder(
    id: 'reminder-1',
    todoId: 'todo-1',
    mode: mode,
    at: at,
    weekdays: weekdays,
    hour: hour,
    minute: minute,
    createdAt: DateTime(2026, 12, 23),
    updatedAt: DateTime(2026, 12, 23),
  );

  /// 打开编辑器并返回草稿容器。对话框关闭后容器里才有值。
  Future<_DraftHolder> openEditor(
    WidgetTester tester, {
    ItemReminder? reminder,
  }) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final holder = _DraftHolder();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  holder.draft = await showTodoEditor(
                    context,
                    categories: const [],
                    reminder: reminder,
                  );
                },
                child: const Text('打开编辑器'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑器'));
    await tester.pumpAndSettle();
    return holder;
  }

  Future<void> fillTitle(WidgetTester tester) async {
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '写周报');
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
  }

  testWidgets('默认选中「无」，保存后没有提醒', (tester) async {
    final holder = await openEditor(tester);

    expect(tester.widget<AppChip>(noneMode).selected, isTrue);
    expect(tester.widget<AppChip>(onceMode).selected, isFalse);
    expect(tester.widget<AppChip>(weeklyMode).selected, isFalse);

    await fillTitle(tester);
    await save(tester);

    expect(holder.draft, isNotNull);
    expect(holder.draft!.reminder, isNull);
  });

  testWidgets('切到「指定时间」后出现日期与时间按钮，保存得到一次性提醒', (tester) async {
    final holder = await openEditor(tester);
    await fillTitle(tester);

    await tester.tap(onceMode);
    await tester.pumpAndSettle();

    expect(onceDate, findsOneWidget);
    expect(onceTime, findsOneWidget);

    await save(tester);

    final draft = holder.draft!.reminder;
    expect(draft, isA<OnceReminderDraft>());
    final at = (draft! as OnceReminderDraft).at;
    expect(at.hour, 9);
    expect(at.minute, 30);
    expect(at.isAfter(DateTime.now()), isTrue);
  });

  testWidgets('编辑已有一次性提醒时回填时刻，过期只提示不拦截', (tester) async {
    final past = DateTime.now().subtract(const Duration(days: 2));
    final holder = await openEditor(
      tester,
      reminder: reminder(
        mode: ItemReminderMode.once,
        at: past,
        hour: past.hour,
        minute: past.minute,
      ),
    );

    expect(tester.widget<AppChip>(onceMode).selected, isTrue);
    expect(
      find.descendant(
        of: onceDate,
        matching: find.text(AppDate.formatShort(past)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: onceTime,
        matching: find.text(AppDate.formatTime(past)),
      ),
      findsOneWidget,
    );
    expect(find.text('该时间已过，保存后不会触发'), findsOneWidget);

    await fillTitle(tester);
    await save(tester);

    expect((holder.draft!.reminder! as OnceReminderDraft).at, past);
  });

  testWidgets('日期选择器带弹簧入场', (tester) async {
    await openEditor(tester);
    await tester.tap(onceMode);
    await tester.pumpAndSettle();

    await tester.tap(onceDate);
    await tester.pump();

    // 框架弹窗的路由过渡无法接管，内容外包了一层弹簧缩放。
    expect(find.byType(TweenAnimationBuilder<double>), findsWidgets);

    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  testWidgets('每周未选任何一天时保存被拦截', (tester) async {
    final holder = await openEditor(tester);
    await fillTitle(tester);

    await tester.tap(weeklyMode);
    await tester.pumpAndSettle();

    // 默认勾选工作日，逐个取消。
    for (var day = 1; day <= 5; day++) {
      await tester.tap(weekday(day));
      await tester.pump();
    }

    await save(tester);

    expect(find.text('请至少选择一天'), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    expect(holder.draft, isNull);
  });

  testWidgets('勾选周一与周三后保存得到每周提醒', (tester) async {
    final holder = await openEditor(tester);
    await fillTitle(tester);

    await tester.tap(weeklyMode);
    await tester.pumpAndSettle();

    for (final day in [2, 4, 5]) {
      await tester.tap(weekday(day));
      await tester.pump();
    }

    await save(tester);

    final draft = holder.draft!.reminder;
    expect(draft, isA<WeeklyReminderDraft>());
    final weekly = draft! as WeeklyReminderDraft;
    expect(weekly.weekdays, 5);
    expect(weekly.hour, 9);
    expect(weekly.minute, 30);
  });

  testWidgets('编辑已有每周提醒时回填勾选与时刻', (tester) async {
    final holder = await openEditor(
      tester,
      reminder: reminder(
        mode: ItemReminderMode.weekly,
        weekdays: 5,
        hour: 14,
        minute: 45,
      ),
    );

    expect(tester.widget<AppChip>(weeklyMode).selected, isTrue);
    expect(tester.widget<AppChip>(weekday(1)).selected, isTrue);
    expect(tester.widget<AppChip>(weekday(3)).selected, isTrue);
    expect(tester.widget<AppChip>(weekday(2)).selected, isFalse);
    expect(
      find.descendant(of: weeklyTime, matching: find.text('14:45')),
      findsOneWidget,
    );

    await fillTitle(tester);
    await save(tester);

    final weekly = holder.draft!.reminder! as WeeklyReminderDraft;
    expect(weekly.weekdays, 5);
    expect(weekly.hour, 14);
    expect(weekly.minute, 45);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_section.dart';
import 'package:wtnotes/features/settings/presentation/widgets/reminder_section.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/main.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

import '../../../support/fake_category_deletion.dart';
import '../../../support/fake_item_reminder_repository.dart';
import '../../../support/fake_reminder_services.dart';
import '../../../support/fake_repositories.dart';

void main() {
  late FakeTodoRepository todos;
  late FakeCategoryRepository categories;
  late FakeReminderRepository reminders;
  late FakeItemReminderRepository itemReminders;
  late FakeAppSettingsRepository settings;
  late FakeNotificationService notifications;

  Future<void> pumpApp(
    WidgetTester tester, {
    NotificationPermission permission = NotificationPermission.granted,
    bool promptShown = true,
    Future<void> Function()? seed,
  }) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    todos = FakeTodoRepository();
    categories = FakeCategoryRepository();
    await categories.seedDefaults();
    reminders = FakeReminderRepository();
    await reminders.seedDefaults();
    itemReminders = FakeItemReminderRepository(todos: todos);
    settings = FakeAppSettingsRepository()..promptShown = promptShown;
    notifications = FakeNotificationService(permission: permission);

    if (seed != null) await seed();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoRepositoryProvider.overrideWith((ref) async => todos),
          categoryRepositoryProvider.overrideWith((ref) async => categories),
          categoryDeletionProvider.overrideWith(
            (ref) async =>
                FakeCategoryDeletion(todos: todos, categories: categories),
          ),
          reminderRepositoryProvider.overrideWith((ref) async => reminders),
          itemReminderRepositoryProvider.overrideWith(
            (ref) async => itemReminders,
          ),
          appSettingsRepositoryProvider.overrideWith((ref) async => settings),
          notificationServiceProvider.overrideWith((ref) => notifications),
          diagnosticsProvider.overrideWith(
            (ref) async => const DiagnosticsInfo(
              databasePath: '/tmp/wtnotes.db',
              schemaVersion: 2,
              logCount: 0,
              categoryCount: 3,
            ),
          ),
        ],
        child: const WTNotesApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  String categoryId(String name) =>
      categories.all.firstWhere((c) => c.name == name).id;

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('设置'),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 提醒重排有 400ms 防抖，需要推进时钟。
  Future<void> settleSync(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  Finder inReminderSection(Finder finder) =>
      find.descendant(of: find.byType(ReminderSection), matching: finder);

  Finder inCategorySection(Finder finder) =>
      find.descendant(of: find.byType(CategorySection), matching: finder);

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(Dialog), matching: finder);

  /// 下拉菜单里的选项。按钮收起时未选中的选项处于 offstage，打开后才 onstage。
  Finder menuItem(String label) => find.descendant(
    of: find.byType(DropdownMenuItem<String>),
    matching: find.text(label),
  );

  /// 点击第一个分类（工作）的删除按钮。
  Future<void> openDeletionDialog(WidgetTester tester) async {
    await tester.tap(
      inCategorySection(find.byIcon(Icons.delete_outline_rounded)).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('启动后按默认时间排期提醒', (tester) async {
    await pumpApp(tester);
    await settleSync(tester);

    expect(notifications.scheduled, isNotEmpty);
    expect(notifications.scheduled.first.title, '待办清单已清空');
  });

  testWidgets('关闭总开关后清空排期', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    await tester.tap(inReminderSection(find.byType(Switch)).first);
    await settleSync(tester);

    expect(settings.enabled, isFalse);
    expect(notifications.scheduled, isEmpty);
  });

  testWidgets('删除提醒时间需要确认', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    expect(inReminderSection(find.text('09:30')), findsOneWidget);

    await tester.tap(
      inReminderSection(find.byIcon(Icons.delete_outline_rounded)).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('删除提醒时间 09:30？'), findsOneWidget);
    expect(find.text('该时间的提醒将不再触发。'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(inReminderSection(find.text('09:30')), findsOneWidget);

    await tester.tap(
      inReminderSection(find.byIcon(Icons.delete_outline_rounded)).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await settleSync(tester);

    expect(inReminderSection(find.text('09:30')), findsNothing);
    expect(notifications.scheduled, isNotEmpty);
  });

  testWidgets('暂停单个提醒时间后不再排期该时刻', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    // 第一个 Switch 是总开关，其后每条提醒时间一个。
    await tester.tap(inReminderSection(find.byType(Switch)).at(1));
    await settleSync(tester);

    expect(inReminderSection(find.text('已暂停')), findsOneWidget);
    expect(
      notifications.scheduled.any((n) => n.at.hour == 9 && n.at.minute == 30),
      isFalse,
    );
    expect(
      notifications.scheduled.any((n) => n.at.hour == 14 && n.at.minute == 30),
      isTrue,
    );
  });

  testWidgets('重复的提醒时间被拒绝并提示', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    await tester.tap(find.text('添加提醒时间'));
    await tester.pumpAndSettle();
    // 时间选择器默认停在 09:30，与已有提醒重复。
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('提醒时间 09:30 已存在'), findsOneWidget);
  });

  testWidgets('权限被拒绝时提示去授权', (tester) async {
    await pumpApp(tester, permission: NotificationPermission.denied);
    await openSettings(tester);

    expect(find.text('未获得系统通知权限'), findsOneWidget);

    await tester.tap(find.text('去授权'));
    await tester.pumpAndSettle();

    expect(notifications.requestPermissionCalls, 1);
  });

  testWidgets('首次启动引导：选择暂不开启后不再打扰', (tester) async {
    await pumpApp(
      tester,
      permission: NotificationPermission.denied,
      promptShown: false,
    );

    expect(find.text('开启待办提醒？'), findsOneWidget);

    await tester.tap(find.text('暂不开启'));
    await tester.pumpAndSettle();

    expect(settings.promptShown, isTrue);
    expect(notifications.requestPermissionCalls, 0);
  });

  testWidgets('首次启动引导：开启后申请权限', (tester) async {
    await pumpApp(
      tester,
      permission: NotificationPermission.denied,
      promptShown: false,
    );

    await tester.tap(find.text('开启提醒'));
    await tester.pumpAndSettle();

    expect(notifications.requestPermissionCalls, 1);
    expect(settings.promptShown, isTrue);
  });

  testWidgets('新建分类出现在列表中', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    final addButton = inCategorySection(find.text('添加分类'));
    await tester.ensureVisible(addButton);
    await tester.pumpAndSettle();
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      '阅读',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(inCategorySection(find.text('阅读')), findsOneWidget);
  });

  testWidgets('删除空分类需要确认', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    expect(inCategorySection(find.text('工作')), findsOneWidget);

    await openDeletionDialog(tester);

    expect(find.text('删除分类「工作」？'), findsOneWidget);
    expect(find.text('该分类下没有事项。删除后无法恢复。'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await settleSync(tester);

    expect(inCategorySection(find.text('工作')), findsNothing);
  });

  testWidgets('删除有占用的分类时列出全部占用条目', (tester) async {
    await pumpApp(
      tester,
      seed: () async {
        final id = categoryId('工作');
        await todos.create(title: '写周报', categoryId: id);
        final done = (await todos.create(
          title: '交报告',
          categoryId: id,
        )).valueOrNull!;
        await todos.complete(done.id);
        final removed = (await todos.create(
          title: '旧任务',
          categoryId: id,
        )).valueOrNull!;
        await todos.softDelete(removed.id);
      },
    );
    await openSettings(tester);
    await openDeletionDialog(tester);

    expect(find.text('删除分类「工作」？'), findsOneWidget);
    expect(find.text('有 3 项事项正在使用这个分类，请选择如何处理'), findsOneWidget);
    expect(inDialog(find.text('写周报')), findsOneWidget);
    expect(inDialog(find.text('交报告')), findsOneWidget);
    expect(inDialog(find.text('旧任务')), findsOneWidget);
    expect(inDialog(find.text('待办')), findsOneWidget);
    expect(inDialog(find.text('已完成')), findsOneWidget);
    expect(inDialog(find.text('回收站')), findsOneWidget);
  });

  testWidgets('统一替换：全部事项改派到所选分类', (tester) async {
    await pumpApp(
      tester,
      seed: () async {
        final id = categoryId('工作');
        await todos.create(title: '写周报', categoryId: id);
        await todos.create(title: '交报告', categoryId: id);
      },
    );
    await openSettings(tester);
    await openDeletionDialog(tester);

    expect(inDialog(find.text('全部 2 项将改为「无分类」')), findsOneWidget);

    await tester.tap(inDialog(find.byType(DropdownButton<String>)));
    await tester.pumpAndSettle();
    await tester.tap(menuItem('生活'));
    await tester.pumpAndSettle();

    expect(inDialog(find.text('全部 2 项将改为「生活」')), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除分类'));
    await settleSync(tester);

    expect(inCategorySection(find.text('工作')), findsNothing);
    final target = categoryId('生活');
    expect(todos.items.every((e) => e.categoryId == target), isTrue);
  });

  testWidgets('逐条指定：初值全为无分类，可逐条改', (tester) async {
    await pumpApp(
      tester,
      seed: () async {
        final id = categoryId('工作');
        await todos.create(title: '写周报', categoryId: id);
        await todos.create(title: '交报告', categoryId: id);
      },
    );
    await openSettings(tester);
    await openDeletionDialog(tester);

    await tester.tap(find.text('逐条指定'));
    await tester.pumpAndSettle();

    expect(inDialog(find.byType(DropdownButton<String>)), findsNWidgets(2));
    expect(inDialog(find.text('无分类')), findsNWidgets(2));

    await tester.tap(inDialog(find.byType(DropdownButton<String>)).first);
    await tester.pumpAndSettle();
    await tester.tap(menuItem('学习'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '删除分类'));
    await settleSync(tester);

    expect(
      todos.items.firstWhere((e) => e.title == '写周报').categoryId,
      categoryId('学习'),
    );
    expect(todos.items.firstWhere((e) => e.title == '交报告').categoryId, isNull);
  });

  testWidgets('改派时可当场新建分类并自动选中', (tester) async {
    await pumpApp(
      tester,
      seed: () async {
        await todos.create(title: '写周报', categoryId: categoryId('工作'));
      },
    );
    await openSettings(tester);
    await openDeletionDialog(tester);

    await tester.tap(inDialog(find.byType(DropdownButton<String>)));
    await tester.pumpAndSettle();
    await tester.tap(menuItem('＋ 新建分类…'));
    await tester.pumpAndSettle();

    expect(find.text('新建分类'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog).last,
        matching: find.byType(TextField),
      ),
      '阅读',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(inDialog(find.text('全部 1 项将改为「阅读」')), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除分类'));
    await settleSync(tester);

    final created = categories.all.firstWhere((c) => c.name == '阅读');
    expect(todos.items.single.categoryId, created.id);
    expect(inCategorySection(find.text('工作')), findsNothing);
  });

  testWidgets('取消改派对话框不删除分类', (tester) async {
    await pumpApp(
      tester,
      seed: () async {
        await todos.create(title: '写周报', categoryId: categoryId('工作'));
      },
    );
    await openSettings(tester);
    await openDeletionDialog(tester);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(inCategorySection(find.text('工作')), findsOneWidget);
    expect(todos.items.single.categoryId, categoryId('工作'));
  });
}

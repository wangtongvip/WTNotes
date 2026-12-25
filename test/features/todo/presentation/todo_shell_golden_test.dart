import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/widgets/todo_card.dart';
import 'package:wtnotes/main.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';

import '../../../support/fake_item_reminder_repository.dart';
import '../../../support/fake_reminder_services.dart';
import '../../../support/fake_repositories.dart';

/// 渲染真实界面并导出 PNG，用于人工/AI 目视检查视觉设计。
/// 运行：`flutter test --update-goldens test/features/todo/presentation/todo_shell_golden_test.dart`
void main() {
  Future<(FakeTodoRepository, FakeCategoryRepository)> seeded() async {
    final todo = FakeTodoRepository();
    final category = FakeCategoryRepository();
    await category.seedDefaults();
    final categories = (await category.list()).valueOrNull!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    await todo.create(
      title: '提交季度复盘报告',
      note: '附上 Q3 数据对比图表与三条改进结论',
      dueDate: today.subtract(const Duration(days: 2)),
      categoryId: categories[0].id,
    );
    await todo.create(
      title: '预约体检',
      dueDate: today,
      categoryId: categories[1].id,
    );
    await todo.create(
      title: '整理书架上的技术书',
      note: '把不再需要的捐给社区图书馆',
      categoryId: categories[1].id,
    );
    await todo.create(
      title: '读完《设计心理学》第四章',
      dueDate: today.add(const Duration(days: 3)),
      categoryId: categories[2].id,
    );
    await todo.create(title: '回复客户邮件', categoryId: categories[0].id);
    final done = await todo.create(
      title: '预订周末会议室',
      note: '已确认投影与白板可用',
      categoryId: categories[0].id,
    );
    await todo.complete(done.valueOrNull!.id);

    return (todo, category);
  }

  Future<void> pump(
    WidgetTester tester, {
    required FakeTodoRepository todo,
    required FakeCategoryRepository category,
    Size size = const Size(1280, 800),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final reminders = FakeReminderRepository();
    await reminders.seedDefaults();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoRepositoryProvider.overrideWith((ref) async => todo),
          categoryRepositoryProvider.overrideWith((ref) async => category),
          reminderRepositoryProvider.overrideWith((ref) async => reminders),
          itemReminderRepositoryProvider.overrideWith(
            (ref) async => FakeItemReminderRepository(todos: todo),
          ),
          appSettingsRepositoryProvider.overrideWith(
            (ref) async => FakeAppSettingsRepository(),
          ),
          notificationServiceProvider.overrideWith(
            (ref) => FakeNotificationService(),
          ),
          diagnosticsProvider.overrideWith(
            (ref) async => const DiagnosticsInfo(
              databasePath: '/Users/wangtong/Library/Containers/com.example.wtnotes/Data/wtnotes.db',
              schemaVersion: 1,
              logCount: 18,
              categoryCount: 3,
            ),
          ),
        ],
        child: const WTNotesApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(WTNotesApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('desktop-light', (tester) async {
    final (todo, category) = await seeded();
    await pump(tester, todo: todo, category: category);
    await shot(tester, 'desktop-light');
  });

  testWidgets('desktop-dark', (tester) async {
    final (todo, category) = await seeded();
    await pump(
      tester,
      todo: todo,
      category: category,
      brightness: Brightness.dark,
    );
    await shot(tester, 'desktop-dark');
  });

  testWidgets('desktop-empty', (tester) async {
    final category = FakeCategoryRepository();
    await category.seedDefaults();
    await pump(tester, todo: FakeTodoRepository(), category: category);
    await shot(tester, 'desktop-empty');
  });

  testWidgets('desktop-completed', (tester) async {
    final (todo, category) = await seeded();
    await pump(tester, todo: todo, category: category);
    await tester.tap(find.text('已完成'));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-completed');
  });

  testWidgets('desktop-completed-empty', (tester) async {
    final category = FakeCategoryRepository();
    await category.seedDefaults();
    await pump(tester, todo: FakeTodoRepository(), category: category);
    await tester.tap(find.text('已完成'));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-completed-empty');
  });

  testWidgets('desktop-trash', (tester) async {
    final (todo, category) = await seeded();
    final active = (await todo.listActive()).valueOrNull!;
    await todo.softDelete(active.first.id);
    await todo.softDelete(active.last.id);
    await pump(tester, todo: todo, category: category);
    await tester.tap(find.text('回收站'));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-trash');
  });

  testWidgets('desktop-editor', (tester) async {
    final (todo, category) = await seeded();
    await pump(tester, todo: todo, category: category);
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-editor');
  });

  testWidgets('desktop-hover', (tester) async {
    final (todo, category) = await seeded();
    await pump(tester, todo: todo, category: category);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
      location: tester.getCenter(find.byType(TodoCard).first),
    );
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-hover');
  });

  testWidgets('desktop-settings', (tester) async {
    final (todo, category) = await seeded();
    await pump(tester, todo: todo, category: category);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-settings');
  });

  testWidgets('desktop-settings-dark', (tester) async {
    final (todo, category) = await seeded();
    await pump(
      tester,
      todo: todo,
      category: category,
      brightness: Brightness.dark,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-settings-dark');
  });

  testWidgets('mobile-light', (tester) async {
    final (todo, category) = await seeded();
    await pump(
      tester,
      todo: todo,
      category: category,
      size: const Size(390, 844),
    );
    await shot(tester, 'mobile-light');
  });

  testWidgets('mobile-dark', (tester) async {
    final (todo, category) = await seeded();
    await pump(
      tester,
      todo: todo,
      category: category,
      size: const Size(390, 844),
      brightness: Brightness.dark,
    );
    await shot(tester, 'mobile-dark');
  });

  testWidgets('mobile-settings', (tester) async {
    final (todo, category) = await seeded();
    await pump(
      tester,
      todo: todo,
      category: category,
      size: const Size(390, 844),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await shot(tester, 'mobile-settings');
  });
}

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/todo_shell_page.dart';
import 'package:wtnotes/main.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge_provider.dart';

import '../../../support/fake_item_reminder_repository.dart';
import '../../../support/fake_reminder_services.dart';
import '../../../support/fake_repositories.dart';
import '../../../support/fake_widget_bridge.dart';

void main() {
  late FakeTodoRepository todos;
  late FakeWidgetBridge bridge;

  Future<void> pumpApp(
    WidgetTester tester, {
    String? initialLink,
    Future<void> Function(FakeTodoRepository todos)? seed,
  }) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    todos = FakeTodoRepository();
    final categories = FakeCategoryRepository();
    await categories.seedDefaults();
    final reminders = FakeReminderRepository();
    await reminders.seedDefaults();
    final itemReminders = FakeItemReminderRepository(todos: todos);
    final settings = FakeAppSettingsRepository()..promptShown = true;
    bridge = FakeWidgetBridge(initial: initialLink);
    addTearDown(bridge.dispose);

    if (seed != null) await seed(todos);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoRepositoryProvider.overrideWith((ref) async => todos),
          categoryRepositoryProvider.overrideWith((ref) async => categories),
          reminderRepositoryProvider.overrideWith((ref) async => reminders),
          itemReminderRepositoryProvider.overrideWith(
            (ref) async => itemReminders,
          ),
          appSettingsRepositoryProvider.overrideWith((ref) async => settings),
          notificationServiceProvider.overrideWith(
            (ref) => FakeNotificationService(),
          ),
          diagnosticsProvider.overrideWith(
            (ref) async => const DiagnosticsInfo(
              databasePath: '/tmp/wtnotes.db',
              schemaVersion: 2,
              logCount: 0,
              categoryCount: 3,
            ),
          ),
          widgetBridgeProvider.overrideWith((ref) => bridge),
          deepLinkSourceProvider.overrideWith((ref) => bridge),
        ],
        child: const WTNotesApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 小组件发布有 300ms 防抖，提醒重排有 400ms 防抖，需要推进时钟。
  Future<void> settleSync(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  Future<String> addActiveTodo(
    FakeTodoRepository repo, {
    String title = '提交周报',
    DateTime? dueDate,
  }) async {
    final created = await repo.create(title: title, dueDate: dueDate);
    return created.valueOrNull!.id;
  }

  testWidgets('启动后发布一版快照', (tester) async {
    await pumpApp(
      tester,
      seed: (repo) async {
        await addActiveTodo(repo, title: '提交周报');
        await addActiveTodo(repo, title: '买菜');
      },
    );
    await settleSync(tester);

    expect(bridge.published, isNotEmpty);
    final json = jsonDecode(bridge.published.last) as Map<String, dynamic>;
    expect(json['version'], 1);
    expect(json['totalPending'], 2);
    final titles = [
      for (final item in json['items'] as List) (item as Map)['title'],
    ];
    expect(titles, ['提交周报', '买菜']);
  });

  testWidgets('冷启动链接打开对应事项的编辑弹窗', (tester) async {
    await pumpApp(
      tester,
      initialLink: 'wtnotes://todo/fake-1',
      seed: (repo) async {
        await addActiveTodo(repo, title: '提交周报');
      },
    );
    await settleSync(tester);

    expect(find.byType(TodoShellPage), findsOneWidget);
    expect(find.text('编辑事项'), findsOneWidget);
  });

  testWidgets('运行中收到的链接同样打开编辑弹窗', (tester) async {
    late String id;
    await pumpApp(
      tester,
      seed: (repo) async {
        id = await addActiveTodo(repo, title: '提交周报');
      },
    );
    await settleSync(tester);
    expect(find.text('编辑事项'), findsNothing);

    bridge.emitLink('wtnotes://todo/$id');
    await tester.pumpAndSettle();

    expect(find.text('编辑事项'), findsOneWidget);
  });

  testWidgets('已完成或不存在的 id 提示该事项已不存在', (tester) async {
    late String completedId;
    await pumpApp(
      tester,
      seed: (repo) async {
        completedId = await addActiveTodo(repo, title: '已完成事项');
        await repo.complete(completedId);
      },
    );
    await settleSync(tester);

    bridge.emitLink('wtnotes://todo/$completedId');
    await tester.pumpAndSettle();
    expect(find.text('编辑事项'), findsNothing);
    expect(find.text('该事项已不存在'), findsOneWidget);

    bridge.emitLink('wtnotes://todo/missing-id');
    await tester.pumpAndSettle();
    expect(find.text('编辑事项'), findsNothing);
    expect(find.text('该事项已不存在'), findsOneWidget);
  });

  testWidgets('wtnotes:// 仅打开 App，不弹编辑弹窗也不提示', (tester) async {
    await pumpApp(tester, initialLink: 'wtnotes://');
    await settleSync(tester);

    expect(find.text('编辑事项'), findsNothing);
    expect(find.text('该事项已不存在'), findsNothing);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/trash_list_view.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_chip_bar.dart';
import 'package:wtnotes/features/todo/presentation/widgets/trash_card.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

import '../../../support/fake_reminder_services.dart';
import '../../../support/fake_repositories.dart';

void main() {
  late FakeTodoRepository todos;
  late FakeCategoryRepository categories;
  late FakeReminderRepository reminders;
  late FakeAppSettingsRepository settings;
  late FakeNotificationService notifications;

  setUp(() {
    todos = FakeTodoRepository();
    categories = FakeCategoryRepository();
    reminders = FakeReminderRepository();
    settings = FakeAppSettingsRepository()..promptShown = true;
    notifications = FakeNotificationService();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoRepositoryProvider.overrideWith((ref) async => todos),
          categoryRepositoryProvider.overrideWith((ref) async => categories),
          reminderRepositoryProvider.overrideWith((ref) async => reminders),
          appSettingsRepositoryProvider.overrideWith((ref) async => settings),
          notificationServiceProvider.overrideWith((ref) => notifications),
          diagnosticsProvider.overrideWith(
            (ref) async => const DiagnosticsInfo(
              databasePath: '/tmp/wtnotes.db',
              schemaVersion: 2,
              logCount: 0,
              categoryCount: 0,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: TrashListView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 建一条并直接软删除，使其出现在回收站。
  Future<TodoItem> seedDeleted(
    String title, {
    String? categoryId,
    String? note,
  }) async {
    final item = (await todos.create(
      title: title,
      note: note,
      categoryId: categoryId,
    )).valueOrNull!;
    await todos.softDelete(item.id);
    return item;
  }

  /// 写操作后会触发 400ms 防抖的提醒重排，需要推进时钟。
  Future<void> settleSync(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  /// 搜索框有 250ms 防抖。
  Future<void> settleSearch(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  Finder inCard(Finder finder) =>
      find.descendant(of: find.byType(TrashCard), matching: finder);

  Finder inChips(Finder finder) =>
      find.descendant(of: find.byType(CategoryChipBar), matching: finder);

  testWidgets('渲染已删除事项：标题、分类、备注与删除时间', (tester) async {
    final category = (await categories.create(
      name: '工作',
      color: 0xFF4F46E5,
    )).valueOrNull!;
    await seedDeleted('写周报', categoryId: category.id, note: '周五前发出');
    await pumpApp(tester);

    expect(find.text('已删除'), findsOneWidget);
    expect(find.text('1 项'), findsOneWidget);
    expect(inCard(find.text('写周报')), findsOneWidget);
    expect(inCard(find.text('工作')), findsOneWidget);
    expect(inCard(find.text('周五前发出')), findsOneWidget);
    expect(inCard(find.text('删除于 12月23日 09:30')), findsOneWidget);
    expect(find.byIcon(Icons.restore_rounded), findsOneWidget);
    expect(find.byIcon(Icons.delete_forever_outlined), findsOneWidget);
  });

  testWidgets('回收站为空时展示空态且不显示清空按钮', (tester) async {
    await todos.create(title: '还活着');
    await pumpApp(tester);

    expect(find.text('回收站是空的'), findsOneWidget);
    expect(find.text('删除的事项会保留在这里，可随时恢复或彻底删除'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '清空'), findsNothing);
  });

  testWidgets('有筛选但无结果时展示无匹配空态并可清除筛选', (tester) async {
    await seedDeleted('写周报');
    await pumpApp(tester);

    await tester.enterText(find.byType(TextField), '不存在');
    await settleSearch(tester);

    expect(find.text('没有匹配的事项'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, '清除筛选'));
    await tester.pumpAndSettle();

    expect(find.text('写周报'), findsOneWidget);
  });

  testWidgets('恢复无需确认，事项回到原列表', (tester) async {
    final item = await seedDeleted('写周报');
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.restore_rounded));
    await settleSync(tester);

    expect(find.text('写周报'), findsNothing);
    expect(todos.items.singleWhere((e) => e.id == item.id).deletedAt, isNull);
    expect(find.text('回收站是空的'), findsOneWidget);
  });

  testWidgets('彻底删除：取消不执行', (tester) async {
    final item = await seedDeleted('写周报');
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.delete_forever_outlined));
    await tester.pumpAndSettle();

    expect(find.text('彻底删除「写周报」？'), findsOneWidget);
    expect(find.text('此操作不可撤销。'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(find.text('彻底删除「写周报」？'), findsNothing);
    expect(todos.items.any((e) => e.id == item.id), isTrue);
  });

  testWidgets('彻底删除：确认后物理移除', (tester) async {
    final item = await seedDeleted('写周报');
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.delete_forever_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '彻底删除'));
    await settleSync(tester);

    expect(todos.items.any((e) => e.id == item.id), isFalse);
    expect(find.text('回收站是空的'), findsOneWidget);
  });

  testWidgets('清空回收站：取消不清空', (tester) async {
    await seedDeleted('A');
    await seedDeleted('B');
    await pumpApp(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, '清空'));
    await tester.pumpAndSettle();

    expect(find.text('清空回收站？'), findsOneWidget);
    expect(find.text('全部 2 项将被永久删除，不可撤销。'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(todos.items.where((e) => e.isDeleted).length, 2);
  });

  testWidgets('清空回收站：确认后清空全部', (tester) async {
    await seedDeleted('A');
    await seedDeleted('B');
    await todos.create(title: '还活着');
    await pumpApp(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, '清空'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '全部删除'));
    await settleSync(tester);

    expect(todos.items.where((e) => e.isDeleted), isEmpty);
    expect(todos.items.length, 1);
    expect(find.text('回收站是空的'), findsOneWidget);
  });

  testWidgets('搜索按关键字过滤回收站', (tester) async {
    await seedDeleted('写周报');
    await seedDeleted('买牛奶');
    await pumpApp(tester);

    await tester.enterText(find.byType(TextField), '周报');
    await settleSearch(tester);

    expect(find.text('写周报'), findsOneWidget);
    expect(find.text('买牛奶'), findsNothing);
  });

  testWidgets('分类筛选条按分类过滤回收站', (tester) async {
    final work = (await categories.create(
      name: '工作',
      color: 0xFF4F46E5,
    )).valueOrNull!;
    final life = (await categories.create(
      name: '生活',
      color: 0xFF047857,
    )).valueOrNull!;
    await seedDeleted('写周报', categoryId: work.id);
    await seedDeleted('买牛奶', categoryId: life.id);
    await pumpApp(tester);

    await tester.tap(inChips(find.text('工作')));
    await tester.pumpAndSettle();

    expect(find.text('写周报'), findsOneWidget);
    expect(find.text('买牛奶'), findsNothing);
  });
}

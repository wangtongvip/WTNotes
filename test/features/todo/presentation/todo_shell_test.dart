import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_version.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/item_reminder_providers.dart';
import 'package:wtnotes/features/item_reminder/presentation/widgets/reminder_tag.dart';
import 'package:wtnotes/features/settings/presentation/settings_view.dart';
import 'package:wtnotes/features/todo/presentation/completed_list_view.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/todo_list_view.dart';
import 'package:wtnotes/features/todo/presentation/trash_list_view.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_search_field.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_chip_bar.dart';
import 'package:wtnotes/features/todo/presentation/widgets/reorder_drag_handle.dart';
import 'package:wtnotes/features/todo/presentation/widgets/todo_card.dart';
import 'package:wtnotes/features/todo/presentation/widgets/trash_card.dart';
import 'package:wtnotes/main.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

import '../../../support/fake_item_reminder_repository.dart';
import '../../../support/fake_reminder_services.dart';
import '../../../support/fake_repositories.dart';

void main() {
  Future<(FakeTodoRepository, FakeItemReminderRepository)> pumpApp(
    WidgetTester tester, {
    Size size = const Size(800, 600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final todoRepo = FakeTodoRepository();
    final categoryRepo = FakeCategoryRepository();
    final reminderRepo = FakeReminderRepository();
    final itemReminderRepo = FakeItemReminderRepository(todos: todoRepo);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todoRepositoryProvider.overrideWith((ref) async => todoRepo),
          categoryRepositoryProvider.overrideWith((ref) async {
            await categoryRepo.seedDefaults();
            return categoryRepo;
          }),
          reminderRepositoryProvider.overrideWith((ref) async {
            await reminderRepo.seedDefaults();
            return reminderRepo;
          }),
          itemReminderRepositoryProvider.overrideWith(
            (ref) async => itemReminderRepo,
          ),
          appSettingsRepositoryProvider.overrideWith(
            (ref) async => FakeAppSettingsRepository(),
          ),
          notificationServiceProvider.overrideWith(
            (ref) => FakeNotificationService(),
          ),
          diagnosticsProvider.overrideWith(
            (ref) async => const DiagnosticsInfo(
              databasePath: '/tmp/wtnotes.db',
              schemaVersion: 1,
              logCount: 0,
              categoryCount: 3,
            ),
          ),
        ],
        child: const WTNotesApp(),
      ),
    );
    await tester.pumpAndSettle();
    return (todoRepo, itemReminderRepo);
  }

  /// 直接写仓储挂一条提醒，然后刷新标签数据。
  Future<void> attachReminder(
    WidgetTester tester,
    FakeItemReminderRepository reminders,
    String todoId, {
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  }) async {
    await reminders.save(
      todoId: todoId,
      mode: mode,
      at: at,
      weekdays: weekdays,
      hour: hour,
      minute: minute,
    );
    ProviderScope.containerOf(tester.element(find.byType(WTNotesApp)))
        .invalidate(itemRemindersProvider);
    await tester.pumpAndSettle();
  }

  Future<String> onlyTodoId(FakeTodoRepository todos) async =>
      (await todos.listActive()).valueOrNull!.single.id;

  Finder inTodoPage(Finder finder) =>
      find.descendant(of: find.byType(TodoListView), matching: finder);

  Finder inCompletedPage(Finder finder) =>
      find.descendant(of: find.byType(CompletedListView), matching: finder);

  Finder inTrashPage(Finder finder) =>
      find.descendant(of: find.byType(TrashListView), matching: finder);

  Finder inNavBar(Finder finder) =>
      find.descendant(of: find.byType(NavigationBar), matching: finder);

  Finder todoCheckCircle() => inTodoPage(
    find.descendant(
      of: find.byType(TodoCard),
      matching: find.byType(InkResponse),
    ),
  );

  Finder completedCheckCircle() => inCompletedPage(
    find.descendant(
      of: find.byType(TodoCard),
      matching: find.byType(InkResponse),
    ),
  );

  Finder completedSearchField() => inCompletedPage(
    find.descendant(
      of: find.byType(AppSearchField),
      matching: find.byType(TextField),
    ),
  );

  /// 写操作后会触发 400ms 防抖的提醒重排，需要推进时钟。
  Future<void> settleSync(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  Future<void> completeTodoAt(WidgetTester tester, int index) async {
    await tester.tap(todoCheckCircle().at(index));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);
  }

  Finder todoSearchField() => inTodoPage(
    find.descendant(
      of: find.byType(AppSearchField),
      matching: find.byType(TextField),
    ),
  );

  /// 搜索框带 250ms 防抖，需要推进时钟后数据才会刷新。
  Future<void> settleSearch(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  Future<void> createTodo(
    WidgetTester tester, {
    required String title,
    String? note,
  }) async {
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, title);
    if (note != null) {
      await tester.enterText(fields.last, note);
    }
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
  }

  testWidgets('空状态：提示新建，底部导航可见', (tester) async {
    await pumpApp(tester);

    expect(find.text('还没有待办'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('宽屏：显示侧边栏导航', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('v$kAppVersion · 本地存储'), findsOneWidget);
  });

  testWidgets('桌面端窄窗口仍使用侧边栏布局，不退化成手机布局', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await pumpApp(tester, size: const Size(800, 600));

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('v$kAppVersion · 本地存储'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.widgetWithText(FilledButton, '新建'), findsOneWidget);
  });

  testWidgets('新建事项后出现在待办列表', (tester) async {
    await pumpApp(tester);

    await createTodo(tester, title: '写周报', note: '第三章');
    await createTodo(tester, title: '买牛奶');

    expect(inTodoPage(find.byType(TodoCard)), findsNWidgets(2));
    expect(find.text('写周报'), findsOneWidget);
    expect(find.text('第三章'), findsOneWidget);
    expect(inTodoPage(find.text('2 项')), findsOneWidget);
  });

  testWidgets('标题为空时不保存', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('请输入标题'), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('搜索关键字过滤列表', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    await tester.enterText(todoSearchField(), '周报');
    await settleSearch(tester);

    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
    expect(inTodoPage(find.text('筛选出 1 项')), findsOneWidget);

    await tester.tap(inTodoPage(find.byIcon(Icons.close_rounded)));
    await tester.pumpAndSettle();
    expect(inTodoPage(find.byType(TodoCard)), findsNWidgets(2));
  });

  testWidgets('无匹配时提示清除筛选', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.enterText(todoSearchField(), '不存在');
    await settleSearch(tester);

    expect(find.text('没有匹配的事项'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, '清除筛选'));
    await tester.pumpAndSettle();
    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
  });

  testWidgets('分类筛选与取消', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(inTodoPage(find.text('工作')));
    await tester.pumpAndSettle();
    expect(inTodoPage(find.text('没有匹配的事项')), findsOneWidget);

    await tester.tap(inTodoPage(find.text('全部')));
    await tester.pumpAndSettle();
    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
  });

  testWidgets('勾选完成需确认，取消则不完成', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();

    expect(find.text('标记为已完成？'), findsOneWidget);
    expect(find.text('「写周报」将移入已完成列表。'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
  });

  testWidgets('确认完成后进入已完成页，撤销完成也需确认', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    expect(find.text('已标记完成'), findsOneWidget);
    expect(inTodoPage(find.byType(TodoCard)), findsNothing);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.byType(TodoCard)), findsOneWidget);
    expect(inCompletedPage(find.text('1 项')), findsOneWidget);

    await tester.tap(completedCheckCircle());
    await tester.pumpAndSettle();

    expect(find.text('撤销完成？'), findsOneWidget);
    expect(find.text('「写周报」将回到待办列表原位置。'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '撤销完成'));
    await settleSync(tester);

    expect(find.text('还没有完成的事项'), findsOneWidget);
  });

  testWidgets('待办与已完成列表未筛选时展示拖拽手柄，筛选时隐藏', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    expect(inTodoPage(find.byType(ReorderDragHandle)), findsNWidgets(2));
    await tester.enterText(todoSearchField(), '周报');
    await settleSearch(tester);
    expect(inTodoPage(find.byType(ReorderDragHandle)), findsNothing);
    await tester.tap(inTodoPage(find.byIcon(Icons.close_rounded)));
    await tester.pumpAndSettle();

    await completeTodoAt(tester, 0);
    await completeTodoAt(tester, 0);
    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.byType(TodoCard)), findsNWidgets(2));
    expect(inCompletedPage(find.byType(ReorderDragHandle)), findsNWidgets(2));

    await tester.enterText(completedSearchField(), '写周报');
    await settleSearch(tester);
    expect(inCompletedPage(find.byType(TodoCard)), findsOneWidget);
    expect(inCompletedPage(find.byType(ReorderDragHandle)), findsNothing);
  });

  testWidgets('已完成列表可拖拽调整顺序', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: 'A');
    await createTodo(tester, title: 'B');
    await completeTodoAt(tester, 0);
    await completeTodoAt(tester, 0);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();
    expect(inCompletedPage(find.byType(TodoCard)), findsNWidgets(2));
    final cardsBefore = tester
        .widgetList<TodoCard>(inCompletedPage(find.byType(TodoCard)))
        .map((c) => c.item.title)
        .toList();
    expect(cardsBefore, ['B', 'A']);

    final handles = inCompletedPage(find.byType(ReorderDragHandle));
    final drag = await tester.startGesture(tester.getCenter(handles.last));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(
      tester.getCenter(inCompletedPage(find.byType(TodoCard)).first),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await settleSync(tester);

    final cardsAfter = tester
        .widgetList<TodoCard>(inCompletedPage(find.byType(TodoCard)))
        .map((c) => c.item.title)
        .toList();
    expect(cardsAfter, ['A', 'B']);
  });

  testWidgets('拖拽代理不添加带背景的 Material，避免矩形底色溢出圆角卡片', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: 'A');
    await createTodo(tester, title: 'B');

    final activeList = tester.widget<ReorderableListView>(
      inTodoPage(find.byType(ReorderableListView)),
    );
    expect(activeList.proxyDecorator, equals(reorderProxyDecorator));

    final drag = await tester.startGesture(
      tester.getCenter(inTodoPage(find.byType(ReorderDragHandle)).first),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.ancestor(
        of: find.byType(TodoCard),
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.elevation > 0,
        ),
      ),
      findsNothing,
    );
    await drag.up();
    await settleSync(tester);
  });

  testWidgets('已完成列表同样使用无背景的拖拽代理装饰', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: 'A');
    await createTodo(tester, title: 'B');
    await completeTodoAt(tester, 0);
    await completeTodoAt(tester, 0);
    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    final completedList = tester.widget<ReorderableListView>(
      inCompletedPage(find.byType(ReorderableListView)),
    );
    expect(completedList.proxyDecorator, equals(reorderProxyDecorator));

    final drag = await tester.startGesture(
      tester.getCenter(inCompletedPage(find.byType(ReorderDragHandle)).first),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.ancestor(
        of: find.byType(TodoCard),
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.elevation > 0,
        ),
      ),
      findsNothing,
    );
    await drag.up();
    await settleSync(tester);
  });

  testWidgets('删除按钮常驻，触屏设备无需 hover 也能删除', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    expect(
      inTodoPage(find.byIcon(Icons.delete_outline_rounded)),
      findsOneWidget,
    );
    await tester.tap(inTodoPage(find.byIcon(Icons.delete_outline_rounded)));
    await tester.pumpAndSettle();

    expect(find.text('删除「写周报」？'), findsOneWidget);
    expect(find.text('事项会移入回收站，可随时恢复。'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '移入回收站'));
    await settleSync(tester);

    expect(inTodoPage(find.byType(TodoCard)), findsNothing);
    expect(find.text('还没有待办'), findsOneWidget);
  });

  testWidgets('待办页删除取消则不删除', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(inTodoPage(find.byIcon(Icons.delete_outline_rounded)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
  });

  testWidgets('点击卡片进入编辑并保存新标题', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '旧标题');

    await tester.tap(find.text('旧标题'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(find.text('编辑事项'), findsOneWidget);
    await tester.enterText(fields.first, '新标题');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('新标题'), findsOneWidget);
    expect(find.text('旧标题'), findsNothing);
  });

  testWidgets('设置页展示提醒、分类与数据概况', (tester) async {
    await pumpApp(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('设置'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('09:30'), findsOneWidget);
    expect(find.text('14:30'), findsOneWidget);

    // 关于分组在列表底部，需要滚到可见区域。
    await tester.scrollUntilVisible(
      find.text('数据库文件'),
      240,
      scrollable: find.descendant(
        of: find.byType(SettingsView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('数据库文件'), findsOneWidget);
    expect(find.text('数据结构版本'), findsOneWidget);
  });

  testWidgets('点击勾选圈不会同时弹出编辑对话框', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();

    expect(find.text('编辑事项'), findsNothing);
    expect(find.text('标记为已完成？'), findsOneWidget);
  });

  testWidgets('删除按钮不会同时弹出编辑对话框', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(inTodoPage(find.byIcon(Icons.delete_outline_rounded)));
    await tester.pumpAndSettle();

    expect(find.text('编辑事项'), findsNothing);
    expect(find.text('删除「写周报」？'), findsOneWidget);
  });

  testWidgets('已完成页删除需确认，确认后进入回收站', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    await tester.tap(
      inCompletedPage(find.byIcon(Icons.delete_outline_rounded)),
    );
    await tester.pumpAndSettle();

    expect(find.text('删除「写周报」？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '移入回收站'));
    await settleSync(tester);

    expect(find.text('还没有完成的事项'), findsOneWidget);
  });

  testWidgets('已完成页不受待办页筛选影响', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    await tester.tap(
      inTodoPage(
        find.descendant(
          of: find.byType(TodoCard).last,
          matching: find.byType(InkResponse),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    await tester.enterText(todoSearchField(), '周报');
    await settleSearch(tester);
    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
    expect(inTodoPage(find.text('写周报')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('已完成'),
      ),
    );
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.byType(TodoCard)), findsOneWidget);
    expect(find.text('买牛奶'), findsOneWidget);
  });

  testWidgets('已完成页拥有独立搜索框', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.byType(AppSearchField)), findsOneWidget);
  });

  testWidgets('已完成页空态隐藏搜索栏与分类条', (tester) async {
    await pumpApp(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('已完成'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有完成的事项'), findsOneWidget);
    expect(inCompletedPage(find.byType(AppSearchField)), findsNothing);
    expect(inCompletedPage(find.byType(CategoryChipBar)), findsNothing);
  });

  testWidgets('已完成卡片展示完成时间', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.textContaining('完成于 ')), findsOneWidget);
  });

  testWidgets('窄屏底部导航共 4 项', (tester) async {
    await pumpApp(tester);

    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byType(NavigationDestination),
      ),
      findsNWidgets(4),
    );
    for (final label in ['待办', '已完成', '回收站', '设置']) {
      expect(inNavBar(find.text(label)), findsOneWidget);
    }
  });

  testWidgets('切到回收站页可见已删除事项并可恢复', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await tester.tap(inTodoPage(find.byIcon(Icons.delete_outline_rounded)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '移入回收站'));
    await settleSync(tester);

    await tester.tap(inNavBar(find.text('回收站')));
    await tester.pumpAndSettle();

    expect(inTrashPage(find.byType(TrashCard)), findsOneWidget);
    expect(inTrashPage(find.text('写周报')), findsOneWidget);

    await tester.tap(inTrashPage(find.byIcon(Icons.restore_rounded)));
    await settleSync(tester);

    expect(inTrashPage(find.byType(TrashCard)), findsNothing);
    expect(find.text('回收站是空的'), findsOneWidget);
  });

  testWidgets('宽屏侧边栏共 4 项，回收站徽标仅在有删除项时出现', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));
    await createTodo(tester, title: '写周报');

    expect(find.byKey(const ValueKey('nav-badge-回收站')), findsNothing);

    await tester.tap(inTodoPage(find.byIcon(Icons.delete_outline_rounded)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '移入回收站'));
    await settleSync(tester);

    final badge = find.descendant(
      of: find.byKey(const ValueKey('nav-badge-回收站')),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(badge).data, '1');
  });

  testWidgets('主题切换：点击深色后应用切到深色外观', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));

    expect(
      Theme.of(tester.element(find.byType(TodoListView))).brightness,
      Brightness.light,
    );

    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(TodoListView))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('侧边栏徽标显示全部数量而非筛选结果', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    await tester.enterText(todoSearchField(), '周报');
    await settleSearch(tester);

    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
    final badge = find.descendant(
      of: find.byKey(const ValueKey('nav-badge-待办')),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(badge).data, '2');
  });

  testWidgets('搜索输入有防抖，不会每个字符都触发查询', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    await tester.enterText(todoSearchField(), '周报');
    await tester.pump(const Duration(milliseconds: 100));
    expect(inTodoPage(find.byType(TodoCard)), findsNWidgets(2));

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(inTodoPage(find.byType(TodoCard)), findsOneWidget);
  });

  testWidgets('侧边栏菜单悬停过渡只变透明度，不闪深色', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));
    final palette = tester.element(find.text('回收站')).palette;

    final navItem = find
        .ancestor(
          of: find.text('回收站'),
          matching: find.byType(AnimatedContainer),
        )
        .first;

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: tester.getCenter(navItem));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final color =
        (tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: navItem,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;

    // 过渡中途 RGB 必须就是悬停色本身，只有 alpha 在变。
    // 若从透明黑插值，中途会变成半透明深色，相邻菜单会一起闪黑。
    expect(color.r, closeTo(palette.surfaceMuted.r, 0.001));
    expect(color.g, closeTo(palette.surfaceMuted.g, 0.001));
    expect(color.b, closeTo(palette.surfaceMuted.b, 0.001));
    expect(color.a, greaterThan(0));
    expect(color.a, lessThan(1));
  });

  testWidgets('hover 时删除按钮转为警示色', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    final deleteButton = inTodoPage(
      find.descendant(
        of: find.byType(TodoCard),
        matching: find.byType(IconButton),
      ),
    );
    final cardContext = tester.element(find.byType(TodoCard));
    expect(
      tester.widget<IconButton>(deleteButton).color,
      cardContext.palette.textFaint,
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: tester.getCenter(find.byType(TodoCard)));
    await tester.pumpAndSettle();

    expect(
      tester.widget<IconButton>(deleteButton).color,
      cardContext.palette.overdue,
    );
  });

  testWidgets('清空已完成的确认框说明全部数量', (tester) async {
    await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    await createTodo(tester, title: '买牛奶');

    for (var i = 0; i < 2; i++) {
      await tester.tap(todoCheckCircle().first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
      await settleSync(tester);
    }

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, '清空'));
    await tester.pumpAndSettle();

    expect(find.text('清空已完成？'), findsOneWidget);
    expect(find.text('全部 2 项将移入回收站，可随时恢复。'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '移入回收站'));
    await settleSync(tester);

    expect(find.text('还没有完成的事项'), findsOneWidget);
  });

  testWidgets('待办卡片展示每周提醒标签', (tester) async {
    final (todos, reminders) = await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await attachReminder(
      tester,
      reminders,
      await onlyTodoId(todos),
      mode: ItemReminderMode.weekly,
      weekdays: 5,
      hour: 9,
      minute: 30,
    );

    expect(inTodoPage(find.byType(ReminderTag)), findsOneWidget);
    expect(inTodoPage(find.text('每周一、三 09:30')), findsOneWidget);
  });

  testWidgets('过期的一次性提醒标注已过', (tester) async {
    final (todos, reminders) = await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    final past = DateTime.now().subtract(const Duration(days: 1));
    await attachReminder(
      tester,
      reminders,
      await onlyTodoId(todos),
      mode: ItemReminderMode.once,
      at: past,
      hour: past.hour,
      minute: past.minute,
    );

    expect(inTodoPage(find.textContaining('已过')), findsOneWidget);
  });

  testWidgets('已完成页不展示提醒标签', (tester) async {
    final (todos, reminders) = await pumpApp(tester);
    await createTodo(tester, title: '写周报');

    await attachReminder(
      tester,
      reminders,
      await onlyTodoId(todos),
      mode: ItemReminderMode.weekly,
      weekdays: 5,
      hour: 9,
      minute: 30,
    );

    await tester.tap(todoCheckCircle());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '标记完成'));
    await settleSync(tester);

    await tester.tap(inNavBar(find.text('已完成')));
    await tester.pumpAndSettle();

    expect(inCompletedPage(find.byType(TodoCard)), findsOneWidget);
    expect(inCompletedPage(find.byType(ReminderTag)), findsNothing);
  });

  testWidgets('编辑事项把提醒从无改为每周，再改回无', (tester) async {
    final (todos, _) = await pumpApp(tester);
    await createTodo(tester, title: '写周报');
    final todoId = await onlyTodoId(todos);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WTNotesApp)),
    );

    final saveButton = find.widgetWithText(FilledButton, '保存');

    await tester.tap(find.text('写周报'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reminder-mode-weekly')));
    await tester.pumpAndSettle();
    // 提醒区块会把对话框撑高，保存按钮需要滚进可视区。
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await settleSync(tester);

    final saved = await container.read(itemRemindersProvider.future);
    expect(saved[todoId]?.mode, ItemReminderMode.weekly);
    expect(saved[todoId]?.weekdays, ItemReminder.workdays);
    expect(inTodoPage(find.text('工作日 09:30')), findsOneWidget);

    await tester.tap(find.text('写周报'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reminder-mode-none')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await settleSync(tester);

    final cleared = await container.read(itemRemindersProvider.future);
    expect(cleared[todoId], isNull);
    expect(inTodoPage(find.byType(ReminderTag)), findsNothing);
  });
}

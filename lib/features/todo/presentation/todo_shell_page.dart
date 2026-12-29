import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_version.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/item_reminder_providers.dart';
import 'package:wtnotes/features/reminder/presentation/reminder_providers.dart';
import 'package:wtnotes/features/settings/presentation/settings_view.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/completed_list_view.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/todo_editor_dialog.dart';
import 'package:wtnotes/features/todo/presentation/todo_list_view.dart';
import 'package:wtnotes/features/todo/presentation/trash_list_view.dart';
import 'package:wtnotes/features/widget/domain/deep_link.dart';
import 'package:wtnotes/features/widget/presentation/widget_providers.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';
import 'package:wtnotes/platform/widget_bridge/widget_bridge_provider.dart';
import 'package:wtnotes/ui/blurred_dialog.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/layout.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';
import 'package:wtnotes/ui/toast.dart';

/// 应用骨架：宽屏为侧边栏 + 内容区，窄屏为底部导航 + FAB。
class TodoShellPage extends ConsumerStatefulWidget {
  const TodoShellPage({super.key});

  @override
  ConsumerState<TodoShellPage> createState() => _TodoShellPageState();
}

class _TodoShellPageState extends ConsumerState<TodoShellPage>
    with WidgetsBindingObserver {
  int _index = 0;
  StreamSubscription<String>? _linkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _linkSub = ref.read(deepLinkSourceProvider).links.listen((raw) {
      final target = parseDeepLink(raw);
      if (target != null) unawaited(_handleDeepLink(target));
    }, onError: (Object _) {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // 排期只覆盖未来两天，长时间挂后台会耗尽，回到前台需要补排。
    ref.read(reminderSyncProvider.notifier).request();
    ref.read(widgetSyncProvider.notifier).request();
    ref.invalidate(notificationPermissionProvider);
  }

  Future<void> _bootstrap() async {
    ref.read(reminderSyncProvider.notifier).request();
    ref.read(widgetSyncProvider.notifier).request();
    // 不阻塞首次启动引导；链接到达后自行打开编辑弹窗。
    unawaited(_consumeInitialDeepLink());
    await _maybePromptNotifications();
  }

  Future<void> _consumeInitialDeepLink() async {
    DeepLinkTarget? target;
    try {
      target = await ref.read(initialDeepLinkProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted || target == null) return;
    await _handleDeepLink(target);
  }

  /// 小组件点击带来的跳转：切到待办页并打开对应事项的编辑弹窗。
  Future<void> _handleDeepLink(DeepLinkTarget target) async {
    final id = target.todoId;
    if (id == null) return;

    TodoItem? item;
    try {
      final repo = await ref.read(todoRepositoryProvider.future);
      item = (await repo.getById(id)).valueOrNull;
    } catch (_) {
      item = null;
    }
    if (!mounted) return;
    if (item == null || item.isCompleted) {
      showToast(context, '该事项已不存在');
      return;
    }
    setState(() => _index = 0);
    await _openEditor(item: item);
  }

  Future<void> _maybePromptNotifications() async {
    bool shouldPrompt;
    try {
      shouldPrompt = await ref.read(notificationPromptProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted || !shouldPrompt) return;

    final accepted = await showBlurredDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('开启待办提醒？'),
        content: const Text('WTNotes 会在你设定的时间用系统通知提醒检查待办清单，随时可以在设置里关闭。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('暂不开启'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('开启提醒'),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (accepted != true) {
      await ReminderActions(ref).dismissPrompt();
      return;
    }

    final permission = await ReminderActions(ref).requestPermission();
    if (!mounted) return;
    showToast(
      context,
      permission == NotificationPermission.granted
          ? '已开启提醒'
          : '未获得通知权限，可在设置页重新授权',
    );
  }

  Future<void> _openEditor({TodoItem? item}) async {
    List<Category> categories;
    try {
      categories = await ref.read(categoriesProvider.future);
    } catch (_) {
      categories = const <Category>[];
    }

    ItemReminder? reminder;
    if (item != null) {
      try {
        reminder = (await ref.read(itemRemindersProvider.future))[item.id];
      } catch (_) {
        reminder = null;
      }
    }
    if (!mounted) return;

    final draft = await showTodoEditor(
      context,
      item: item,
      categories: categories,
      reminder: reminder,
    );
    if (draft == null || !mounted) return;

    final note = draft.note.isEmpty ? null : draft.note;
    final actions = TodoActions(ref);
    final result = item == null
        ? await actions.create(
            title: draft.title,
            note: note,
            dueDate: draft.dueDate,
            categoryId: draft.categoryId,
            reminder: draft.reminder,
          )
        : await actions.update(
            item.copyWith(
              title: draft.title,
              note: note,
              dueDate: draft.dueDate,
              categoryId: draft.categoryId,
            ),
            reminder: draft.reminder,
          );
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    result.fold(
      onSuccess: (_) => messenger.showSnackBar(
        SnackBar(
          content: Text(item == null ? '已创建「${draft.title}」' : '已保存'),
          width: 360,
        ),
      ),
      onFailure: (error) => messenger.showSnackBar(
        SnackBar(content: Text('保存失败：$error'), width: 360),
      ),
    );
  }

  void _cycleTheme() {
    final notifier = ref.read(themeModeProvider.notifier);
    final next = switch (ref.read(themeModeProvider)) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    notifier.set(next);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = AppLayout.isWide(width);
    final compact = AppLayout.isCompact(width);
    final views = <Widget>[
      TodoListView(
        onCreate: () => _openEditor(),
        onEdit: (i) => _openEditor(item: i),
      ),
      CompletedListView(onEdit: (i) => _openEditor(item: i)),
      const TrashListView(),
      const SettingsView(),
    ];

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
            _openEditor(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: wide
              ? null
              : AppBar(
                  title: const Text('WTNotes'),
                  actions: [
                    IconButton(
                      tooltip: '切换外观',
                      icon: const Icon(Icons.contrast_rounded, size: 20),
                      onPressed: _cycleTheme,
                    ),
                    const SizedBox(width: AppTokens.s1),
                  ],
                ),
          body: wide
              ? Row(
                  children: [
                    _Sidebar(
                      selectedIndex: _index,
                      onSelected: (index) => setState(() => _index = index),
                    ),
                    Expanded(child: _content(views, wide)),
                  ],
                )
              : _content(views, wide),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (index) =>
                      setState(() => _index = index),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.inbox_outlined),
                      selectedIcon: Icon(Icons.inbox_rounded),
                      label: '待办',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.check_circle_outline_rounded),
                      selectedIcon: Icon(Icons.check_circle_rounded),
                      label: '已完成',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.delete_outline_rounded),
                      selectedIcon: Icon(Icons.delete_rounded),
                      label: '回收站',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings_rounded),
                      label: '设置',
                    ),
                  ],
                ),
          floatingActionButton: (!wide && compact && _index == 0)
              ? FloatingActionButton(
                  onPressed: () => _openEditor(),
                  child: const Icon(Icons.add_rounded),
                )
              : null,
        ),
      ),
    );
  }

  Widget _content(List<Widget> views, bool wide) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppTokens.contentMaxWidth),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: wide ? AppTokens.s8 : AppTokens.s4,
          vertical: wide ? AppTokens.s6 : AppTokens.s4,
        ),
        child: IndexedStack(index: _index, children: views),
      ),
    ),
  );
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final activeCount = ref.watch(activeStatsProvider).value?.total;
    final completedCount = ref.watch(completedCountProvider).value;
    final trashCount = ref.watch(trashCountProvider).value;

    return Container(
      width: AppTokens.sidebarWidth,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(right: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          palette.accent,
                          Color.lerp(palette.accent, Colors.black, 0.28)!,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(AppTokens.rSm),
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 19,
                      color: palette.onAccent,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'WTNotes',
                          style: context.title.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '本地优先的待办',
                          style: context.caption.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('视图', style: context.eyebrow.copyWith(fontSize: 11)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.s3),
              child: Column(
                children: [
                  _NavItem(
                    icon: Icons.inbox_outlined,
                    activeIcon: Icons.inbox_rounded,
                    label: '待办',
                    badge: activeCount,
                    selected: selectedIndex == 0,
                    onTap: () => onSelected(0),
                  ),
                  _NavItem(
                    icon: Icons.check_circle_outline_rounded,
                    activeIcon: Icons.check_circle_rounded,
                    label: '已完成',
                    badge: completedCount,
                    selected: selectedIndex == 1,
                    onTap: () => onSelected(1),
                  ),
                  _NavItem(
                    icon: Icons.delete_outline_rounded,
                    activeIcon: Icons.delete_rounded,
                    label: '回收站',
                    badge: trashCount,
                    selected: selectedIndex == 2,
                    onTap: () => onSelected(2),
                  ),
                  _NavItem(
                    icon: Icons.settings_outlined,
                    activeIcon: Icons.settings_rounded,
                    label: '设置',
                    selected: selectedIndex == 3,
                    onTap: () => onSelected(3),
                  ),
                ],
              ),
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppTokens.s3),
              child: _ThemeSwitch(),
            ),
            const SizedBox(height: AppTokens.s3),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Text(
                'v$kAppVersion · 本地存储',
                style: context.caption.copyWith(fontSize: 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? badge;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final selected = widget.selected;
    final count = widget.badge ?? 0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: kMotionDuration,
          curve: kSpring,
          height: 40,
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.s3),
          decoration: BoxDecoration(
            color: selected
                ? palette.accentSoft
                : fadeColor(palette.surfaceMuted, visible: _hovered),
            borderRadius: BorderRadius.circular(AppTokens.rSm),
          ),
          child: Row(
            children: [
              Icon(
                selected ? widget.activeIcon : widget.icon,
                size: 19,
                color: selected ? palette.accent : palette.textMuted,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? palette.accent : palette.text,
                  ),
                ),
              ),
              if (count > 0)
                Container(
                  key: ValueKey('nav-badge-${widget.label}'),
                  constraints: const BoxConstraints(minWidth: 22),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? palette.accent : palette.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppTokens.rPill),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? palette.onAccent : palette.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeSwitch extends ConsumerWidget {
  const _ThemeSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final mode = ref.watch(themeModeProvider);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTokens.rSm),
      ),
      child: Row(
        children: [
          for (final entry in <(ThemeMode, IconData, String)>[
            (ThemeMode.system, Icons.brightness_auto_rounded, '跟随系统'),
            (ThemeMode.light, Icons.light_mode_rounded, '浅色'),
            (ThemeMode.dark, Icons.dark_mode_rounded, '深色'),
          ])
            Expanded(
              child: Tooltip(
                message: entry.$3,
                child: GestureDetector(
                  onTap: () =>
                      ref.read(themeModeProvider.notifier).set(entry.$1),
                  child: AnimatedContainer(
                    duration: kMotionDuration,
                    curve: kSpring,
                    height: 30,
                    decoration: BoxDecoration(
                      color: fadeColor(
                        palette.surface,
                        visible: mode == entry.$1,
                      ),
                      borderRadius: BorderRadius.circular(AppTokens.rXs),
                    ),
                    child: Icon(
                      entry.$2,
                      size: 16,
                      color: mode == entry.$1
                          ? palette.accent
                          : palette.textFaint,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

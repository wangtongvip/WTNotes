import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/reminder_draft.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_chip.dart';
import 'package:wtnotes/ui/blurred_dialog.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 编辑结果。[title] 已去除首尾空格，[note] 为空串时视为无备注。
class TodoDraft {
  const TodoDraft({
    required this.title,
    required this.note,
    required this.dueDate,
    required this.categoryId,
    this.reminder,
  });

  final String title;
  final String note;
  final DateTime? dueDate;
  final String? categoryId;

  /// 用户选择的提醒；null 表示不提醒。
  final ReminderDraft? reminder;
}

/// 打开新建/编辑对话框。用户取消时返回 null。
Future<TodoDraft?> showTodoEditor(
  BuildContext context, {
  TodoItem? item,
  required List<Category> categories,
  ItemReminder? reminder,
}) => showBlurredDialog<TodoDraft>(
  context: context,
  builder: (_) =>
      _TodoEditorDialog(item: item, categories: categories, reminder: reminder),
);

class _TodoEditorDialog extends StatefulWidget {
  const _TodoEditorDialog({
    required this.item,
    required this.categories,
    required this.reminder,
  });

  final TodoItem? item;
  final List<Category> categories;

  /// 该事项已有的提醒，用于回填；null 表示尚未设置。
  final ItemReminder? reminder;

  @override
  State<_TodoEditorDialog> createState() => _TodoEditorDialogState();
}

class _TodoEditorDialogState extends State<_TodoEditorDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item?.title ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.item?.note ?? '',
  );
  late DateTime? _dueDate = widget.item?.dueDate;
  late String? _categoryId = widget.item?.categoryId;
  String? _titleError;

  late _ReminderMode _mode = switch (widget.reminder?.mode) {
    ItemReminderMode.once => _ReminderMode.once,
    ItemReminderMode.weekly => _ReminderMode.weekly,
    null => _ReminderMode.none,
  };
  late DateTime _onceAt = widget.reminder?.at ?? _defaultOnceAt();
  late int _weekdays = widget.reminder?.mode == ItemReminderMode.weekly
      ? widget.reminder!.weekdays
      : ItemReminder.workdays;
  late int _weeklyHour = widget.reminder?.mode == ItemReminderMode.weekly
      ? widget.reminder!.hour
      : 9;
  late int _weeklyMinute = widget.reminder?.mode == ItemReminderMode.weekly
      ? widget.reminder!.minute
      : 30;
  String? _reminderError;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _title.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _titleError = '请输入标题');
      return;
    }
    if (_mode == _ReminderMode.weekly &&
        !ItemReminder.isValidWeekdays(_weekdays)) {
      setState(() => _reminderError = '请至少选择一天');
      return;
    }
    Navigator.of(context).pop(
      TodoDraft(
        title: trimmed,
        note: _note.text.trim(),
        dueDate: _dueDate,
        categoryId: _categoryId,
        reminder: switch (_mode) {
          _ReminderMode.none => null,
          _ReminderMode.once => OnceReminderDraft(at: _onceAt),
          _ReminderMode.weekly => WeeklyReminderDraft(
            weekdays: _weekdays,
            hour: _weeklyHour,
            minute: _weeklyMinute,
          ),
        },
      ),
    );
  }

  void _switchMode(_ReminderMode mode) {
    setState(() {
      _mode = mode;
      _reminderError = null;
    });
  }

  void _toggleWeekday(int day) {
    setState(() {
      _weekdays ^= ItemReminder.weekdayBit(day);
      _reminderError = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      builder: springScaleIn,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() => _dueDate = AppDate.startOfDay(picked));
  }

  Future<void> _pickOnceDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      builder: springScaleIn,
      initialDate: _onceAt,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(
      () => _onceAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _onceAt.hour,
        _onceAt.minute,
      ),
    );
  }

  Future<void> _pickOnceTime() async {
    final picked = await showTimePicker(
      context: context,
      builder: springScaleIn,
      initialTime: TimeOfDay(hour: _onceAt.hour, minute: _onceAt.minute),
    );
    if (picked == null) return;
    setState(
      () => _onceAt = DateTime(
        _onceAt.year,
        _onceAt.month,
        _onceAt.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  Future<void> _pickWeeklyTime() async {
    final picked = await showTimePicker(
      context: context,
      builder: springScaleIn,
      initialTime: TimeOfDay(hour: _weeklyHour, minute: _weeklyMinute),
    );
    if (picked == null) return;
    setState(() {
      _weeklyHour = picked.hour;
      _weeklyMinute = picked.minute;
    });
  }

  /// 首次切到「指定时间」时的默认时刻：今天 09:30，已过则明天 09:30。
  static DateTime _defaultOnceAt() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9, 30);
    return today.isAfter(now) ? today : today.add(const Duration(days: 1));
  }

  static String _formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Widget _reminderModeChips() => Wrap(
    spacing: AppTokens.s2,
    runSpacing: AppTokens.s2,
    children: [
      AppChip(
        key: const ValueKey('reminder-mode-none'),
        label: '无',
        selected: _mode == _ReminderMode.none,
        onTap: () => _switchMode(_ReminderMode.none),
      ),
      AppChip(
        key: const ValueKey('reminder-mode-once'),
        label: '指定时间',
        selected: _mode == _ReminderMode.once,
        onTap: () => _switchMode(_ReminderMode.once),
      ),
      AppChip(
        key: const ValueKey('reminder-mode-weekly'),
        label: '每周',
        selected: _mode == _ReminderMode.weekly,
        onTap: () => _switchMode(_ReminderMode.weekly),
      ),
    ],
  );

  Widget _onceEditor(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppTokens.s3),
        Wrap(
          spacing: AppTokens.s2,
          runSpacing: AppTokens.s2,
          children: [
            OutlinedButton(
              key: const ValueKey('reminder-once-date'),
              onPressed: _pickOnceDate,
              child: Text(AppDate.formatShort(_onceAt)),
            ),
            OutlinedButton(
              key: const ValueKey('reminder-once-time'),
              onPressed: _pickOnceTime,
              child: Text(AppDate.formatTime(_onceAt)),
            ),
          ],
        ),
        if (_onceAt.isBefore(DateTime.now())) ...[
          const SizedBox(height: AppTokens.s2),
          Text(
            '该时间已过，保存后不会触发',
            style: context.caption.copyWith(color: palette.overdue),
          ),
        ],
      ],
    );
  }

  Widget _weeklyEditor(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppTokens.s3),
        Wrap(
          spacing: AppTokens.s2,
          runSpacing: AppTokens.s2,
          children: [
            for (var day = 1; day <= 7; day++)
              AppChip(
                key: ValueKey('reminder-weekday-$day'),
                label: _weekdayNames[day - 1],
                selected: _weekdays & ItemReminder.weekdayBit(day) != 0,
                onTap: () => _toggleWeekday(day),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.s3),
        OutlinedButton(
          key: const ValueKey('reminder-weekly-time'),
          onPressed: _pickWeeklyTime,
          child: Text(_formatTime(_weeklyHour, _weeklyMinute)),
        ),
        if (_reminderError != null) ...[
          const SizedBox(height: AppTokens.s2),
          Text(
            _reminderError!,
            style: context.caption.copyWith(color: palette.overdue),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEditing = widget.item != null;
    final today = DateTime.now();
    final tomorrow = today.add(const Duration(days: 1));

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s4,
        vertical: AppTokens.s4,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTokens.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEditing ? '编辑事项' : '新建事项',
                style: context.headline.copyWith(fontSize: 20),
              ),
              const SizedBox(height: AppTokens.s5),
              TextField(
                controller: _title,
                autofocus: true,
                style: context.body,
                onChanged: (_) {
                  if (_titleError != null) setState(() => _titleError = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: '要做什么？',
                  hintStyle: context.caption.copyWith(color: palette.textMuted),
                  errorText: _titleError,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s3,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s3),
              TextField(
                controller: _note,
                style: context.body,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: '备注（可选）',
                  hintStyle: context.caption.copyWith(color: palette.textMuted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s3,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s5),
              const _FieldLabel(text: '截止日期'),
              const SizedBox(height: AppTokens.s2),
              Wrap(
                spacing: AppTokens.s2,
                runSpacing: AppTokens.s2,
                children: [
                  AppChip(
                    label: '无',
                    selected: _dueDate == null,
                    onTap: () => setState(() => _dueDate = null),
                  ),
                  AppChip(
                    label: '今天',
                    selected: _isSameDay(_dueDate, today),
                    onTap: () =>
                        setState(() => _dueDate = AppDate.startOfDay(today)),
                  ),
                  AppChip(
                    label: '明天',
                    selected: _isSameDay(_dueDate, tomorrow),
                    onTap: () =>
                        setState(() => _dueDate = AppDate.startOfDay(tomorrow)),
                  ),
                  AppChip(
                    label: _dueDate == null
                        ? '自定义'
                        : AppDate.formatShort(_dueDate!),
                    selected:
                        _dueDate != null &&
                        !_isSameDay(_dueDate, today) &&
                        !_isSameDay(_dueDate, tomorrow),
                    onTap: _pickDate,
                  ),
                ],
              ),
              if (widget.categories.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s5),
                const _FieldLabel(text: '分类'),
                const SizedBox(height: AppTokens.s2),
                Wrap(
                  spacing: AppTokens.s2,
                  runSpacing: AppTokens.s2,
                  children: [
                    AppChip(
                      label: '无分类',
                      selected: _categoryId == null,
                      onTap: () => setState(() => _categoryId = null),
                    ),
                    for (final category in widget.categories)
                      AppChip(
                        label: category.name,
                        dotColor: Color(category.color),
                        selected: _categoryId == category.id,
                        onTap: () => setState(() => _categoryId = category.id),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppTokens.s5),
              const _FieldLabel(text: '提醒'),
              const SizedBox(height: AppTokens.s2),
              _reminderModeChips(),
              if (_mode == _ReminderMode.once) _onceEditor(context),
              if (_mode == _ReminderMode.weekly) _weeklyEditor(context),
              const SizedBox(height: AppTokens.s6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: AppTokens.s2),
                  FilledButton(onPressed: _submit, child: const Text('保存')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isSameDay(DateTime? a, DateTime b) =>
      a != null && AppDate.isSameDay(a, b);
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.caption.copyWith(fontWeight: FontWeight.w600));
}

enum _ReminderMode { none, once, weekly }

const List<String> _weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 搜索框。输入带防抖，清除按钮立即生效；聚焦时切换为描边 + 柔光。
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = '搜索事项',
    this.debounce = const Duration(milliseconds: 250),
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final Duration debounce;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  final FocusNode _focus = FocusNode();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _onFocusChanged() => setState(() {});

  void _emit(String value, {bool immediate = false}) {
    _timer?.cancel();
    if (immediate) {
      widget.onChanged(value);
      return;
    }
    _timer = Timer(widget.debounce, () {
      if (!mounted) return;
      widget.onChanged(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final focused = _focus.hasFocus;

    return AnimatedContainer(
      duration: kMotionDuration,
      curve: kSpring,
      height: 42,
      decoration: BoxDecoration(
        color: focused ? palette.surface : palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTokens.rSm),
        border: Border.all(
          color: fadeColor(palette.accent, visible: focused),
          width: 1.5,
        ),
        boxShadow: focused
            ? [
                BoxShadow(
                  color: palette.accent.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(
            Icons.search_rounded,
            size: 18,
            color: focused ? palette.accent : palette.textFaint,
          ),
          const SizedBox(width: AppTokens.s2),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              onChanged: (value) => _emit(value),
              style: context.body,
              cursorColor: palette.accent,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                hintText: widget.hint,
                hintStyle: context.caption.copyWith(color: palette.textMuted),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox(width: 14)
                : IconButton(
                    tooltip: '清除',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: palette.textMuted,
                    ),
                    onPressed: () {
                      widget.controller.clear();
                      _emit('', immediate: true);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

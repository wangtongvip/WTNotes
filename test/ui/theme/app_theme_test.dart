import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// WCAG 2.1 相对亮度。
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 配色对比度守卫：色板一旦被改动导致可读性下降，这里会立刻失败。
void main() {
  const textThreshold = 4.5; // WCAG AA 正文
  const nonTextThreshold = 3.0; // WCAG AA 图标与描边

  for (final (name, theme) in <(String, ThemeData)>[
    ('浅色', AppTheme.light()),
    ('深色', AppTheme.dark()),
  ]) {
    group('$name主题', () {
      final p = theme.extension<AppPalette>()!;

      test('正文在卡片与背景上可读', () {
        expect(
          _contrast(p.text, p.surface),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.text, p.background),
          greaterThanOrEqualTo(textThreshold),
        );
      });

      test('次要文字在卡片与背景上可读', () {
        expect(
          _contrast(p.textMuted, p.surface),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.textMuted, p.background),
          greaterThanOrEqualTo(textThreshold),
        );
      });

      test('强调色及其前景配对可读', () {
        expect(
          _contrast(p.accent, p.surface),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.accent, p.accentSoft),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.onAccent, p.accent),
          greaterThanOrEqualTo(textThreshold),
        );
      });

      test('状态色在各自浅底上可读', () {
        expect(
          _contrast(p.overdue, p.overdueSoft),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.today, p.todaySoft),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.success, p.successSoft),
          greaterThanOrEqualTo(textThreshold),
        );
        expect(
          _contrast(p.onOverdue, p.overdue),
          greaterThanOrEqualTo(textThreshold),
        );
      });

      test('图标满足非文本对比度', () {
        expect(
          _contrast(p.textFaint, p.surface),
          greaterThanOrEqualTo(nonTextThreshold),
        );
      });

      test('Snackbar 操作链接可读', () {
        expect(
          _contrast(theme.snackBarTheme.actionTextColor!, p.snackBackground),
          greaterThanOrEqualTo(textThreshold),
        );
      });
    });
  }
}

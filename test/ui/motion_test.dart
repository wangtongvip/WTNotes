import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/motion.dart';

void main() {
  group('kSpring（不越界）', () {
    test('起点与终点精确', () {
      expect(kSpring.transform(0), 0);
      expect(kSpring.transform(1), 1);
    });

    test('全程落在 0~1，不越界', () {
      for (var i = 0; i <= 100; i++) {
        expect(kSpring.transform(i / 100), inInclusiveRange(0, 1));
      }
    });

    test('起步比线性快', () {
      expect(kSpring.transform(0.2), greaterThan(0.2));
    });

    test('单调上升，不回落', () {
      var previous = 0.0;
      for (var i = 0; i <= 100; i++) {
        final value = kSpring.transform(i / 100);
        expect(value, greaterThanOrEqualTo(previous - 1e-9));
        previous = value;
      }
    });
  });

  group('kSpringBounce（轻微回弹）', () {
    test('终点回到 1', () {
      expect(kSpringBounce.transform(1), 1);
    });

    test('峰值略高于 1 但不超过 5%', () {
      var peak = 0.0;
      for (var i = 0; i <= 200; i++) {
        peak = math.max(peak, kSpringBounce.transform(i / 200));
      }

      expect(peak, greaterThan(1.0));
      expect(peak, lessThan(1.05));
    });
  });

  test('弹簧时长保持快速', () {
    expect(kMotionDuration.inMilliseconds, inInclusiveRange(180, 280));
  });

  group('fadeColor（状态切换的颜色）', () {
    const base = Color(0xFFF1F3F5);

    test('隐藏时只把 alpha 归零，RGB 不变', () {
      final hidden = fadeColor(base, visible: false);

      expect(hidden.a, 0);
      expect(hidden.r, base.r);
      expect(hidden.g, base.g);
      expect(hidden.b, base.b);
    });

    test('显示时就是原色', () {
      expect(fadeColor(base, visible: true), base);
    });

    test('两者插值中途不会变暗', () {
      final mid = Color.lerp(fadeColor(base, visible: false), base, 0.5)!;

      expect(mid.r, base.r);
      expect(mid.g, base.g);
      expect(mid.b, base.b);
      expect(mid.a, closeTo(0.5, 0.001));
    });
  });

  group('springScaleIn（框架弹窗内容的弹簧入场）', () {
    testWidgets('从 0.94 弹簧放大并停在原尺寸', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Builder(
              builder: (context) => springScaleIn(
                context,
                const SizedBox(width: 100, height: 100),
              ),
            ),
          ),
        ),
      );

      double scale() => tester
          .widget<Transform>(
            find.descendant(
              of: find.byType(TweenAnimationBuilder<double>),
              matching: find.byType(Transform),
            ),
          )
          .transform
          .storage[0];

      expect(scale(), kSpringScaleFrom);
      expect(scale(), lessThan(1));

      await tester.pumpAndSettle();
      expect(scale(), 1.0);
    });

    testWidgets('没有内容时也不报错', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(builder: (context) => springScaleIn(context, null)),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    });
  });
}

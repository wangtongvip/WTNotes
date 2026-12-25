import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/app_version.dart';

void main() {
  test('kAppVersion 与 pubspec.yaml 的 version 一致', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\S+)\+(\d+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);

    expect(match, isNotNull, reason: 'pubspec.yaml 缺少 version: x.y.z+n');
    expect(kAppVersion, match!.group(1));
    expect(int.parse(match.group(2)!), greaterThanOrEqualTo(1));
  });

  test('CHANGELOG.md 记录了当前版本的改动', () {
    final changelog = File('CHANGELOG.md').readAsStringSync();

    expect(
      RegExp(
        '^## .*${RegExp.escape(kAppVersion)}',
        multiLine: true,
      ).hasMatch(changelog),
      isTrue,
      reason: 'CHANGELOG.md 缺少 $kAppVersion 的条目',
    );
  });
}
# 阶段 1A：领域层与数据层 实施计划

**目标：** 搭建 Flutter 工程骨架，实现可独立测试的领域层与数据层（实体、Repository 接口、sqflite DAO、稀疏排序、change_log），结束时 `flutter test` 全绿且不依赖任何平台通道。

**架构：** 严格单向依赖 `presentation → domain → data → platform`。本阶段只做 `core`、`domain`、`data` 三层，不写任何 UI。领域层是纯 Dart，不依赖 sqflite、Riverpod、Flutter；数据层用 sqflite 访问 SQLite，并通过 `sqflite_common_ffi` 让测试在纯 Dart 环境运行。所有写操作在单个事务内同时落业务表与 `change_log`。

**技术栈：** Flutter stable、Dart 3、`sqflite` + `sqflite_common_ffi`、`flutter_riverpod`（本阶段仅占位，1B 使用）、`path`

## 全局约束

- 所有实体统一携带 `id`（UUID v7）、`created_at`、`updated_at`、`deleted_at`
- 删除一律软删除，禁止物理删除
- 失败统一用 `Result<T>` 封装，不向调用方抛异常
- 领域层禁止 import `sqflite`、`flutter/*`、`flutter_riverpod`
- `position` 采用稀疏步长，初始间隔 1024；相邻间隔小于 1 时整体重排
- 每次写入必须在同一事务内写 `change_log`
- 截止日期只精确到日，内部统一存为本地零点时间戳
- 时间戳字段统一存毫秒 epoch（INTEGER）
- 测试一律使用 `sqflite_common_ffi` 内存数据库，不依赖平台通道

## 文件结构

```
lib/
  core/
    result.dart                    Result<T> 失败封装
    uuid_v7.dart                   UUID v7 生成器（自实现，无第三方依赖）
    clock.dart                     时间抽象，供测试注入
    app_date.dart                  日期工具：日归一化、逾期判断、格式化
  features/
    todo/
      domain/
        todo_item.dart             待办实体
        todo_status.dart           待办状态枚举
        todo_repository.dart       Repository 接口
        todo_repository_impl.dart  ← 实际放在 data/，见下
      data/
        todo_dao.dart              待办表读写
        todo_repository_impl.dart  Repository 实现
    category/
      domain/
        category.dart              分类实体
        category_repository.dart   Repository 接口
      data/
        category_dao.dart
        category_repository_impl.dart
    sync/
      data/
        change_log_dao.dart        变更日志
        change_op.dart             变更类型枚举
  data/
    app_database.dart              建表、迁移、连接管理
    position_helper.dart           稀疏排序算法
    seed.dart                      预设分类
test/
  core/result_test.dart
  core/uuid_v7_test.dart
  core/app_date_test.dart
  data/position_helper_test.dart
  data/app_database_test.dart
  features/todo/todo_repository_impl_test.dart
  features/category/category_repository_impl_test.dart
  features/sync/change_log_dao_test.dart
  integration/data_layer_flow_test.dart
```

## 任务 0：安装 Flutter SDK 并验证环境

**涉及文件：**
- 无（工作区外，工具链准备）

**接口契约：**
- 产出：可用的 `flutter` 命令，版本记录在 `docs/plans/env-notes.md`

- [ ] **步骤 1：克隆 Flutter stable 到工作区外**

```bash
mkdir -p ~/development
git clone https://github.com/flutter/flutter.git -b stable --depth 1 ~/development/flutter
```

预期：克隆成功，耗时数分钟。

- [ ] **步骤 2：验证版本**

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter --version
```

预期：输出 `Flutter 3.x.x • channel stable` 与 Dart 版本号。记录该版本号到后续所有任务。

- [ ] **步骤 3：检查环境**

```bash
flutter doctor
```

预期：Android toolchain、Xcode、Chrome 等项状态可见。macOS 一项可能为 `[!]`（缺 CocoaPods 已装则正常）。若 Xcode 报未接受许可，执行 `sudo xcodebuild -license accept` 后重试。

- [ ] **步骤 4：把 PATH 写入 shell 配置（需用户执行）**

提示用户执行以下命令，本步骤不代劳（会修改工作区外的用户配置）：

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
```

- [ ] **步骤 5：记录环境信息**

创建 `docs/plans/env-notes.md`，写入 Flutter 版本号、Dart 版本号、`flutter doctor` 输出摘要。

## 任务 1：创建工程骨架与依赖

**涉及文件：**
- 新建：整个 Flutter 工程骨架（`pubspec.yaml`、`lib/main.dart`、`analysis_options.yaml`、各平台目录）
- 修改：`pubspec.yaml`

**接口契约：**
- 消费：无
- 产出：可运行 `flutter test` 与 `flutter analyze` 的工程；包名 `wtnotes`

- [ ] **步骤 1：初始化 git 仓库并创建工程**

工作区已存在 `docs/`，`flutter create` 在非空目录可正常工作。

```bash
cd /Users/wangtong/Documents/Projects/WTNotes
git init
flutter create . --org com.wtnotes --project-name wtnotes --platforms=macos,windows,android,ios
```

预期：生成 `lib/`、`test/`、`android/`、`ios/`、`macos/`、`windows/`、`pubspec.yaml`。

- [ ] **步骤 2：添加依赖**

```bash
flutter pub add flutter_riverpod sqflite sqflite_common_ffi path
flutter pub add --dev flutter_lints
```

预期：`pubspec.yaml` 的 `dependencies` 出现四个包，`dev_dependencies` 出现 `flutter_lints`。

- [ ] **步骤 3：建立目录结构**

```bash
mkdir -p lib/core lib/data lib/features/todo/domain lib/features/todo/data \
  lib/features/category/domain lib/features/category/data \
  lib/features/sync/data \
  test/core test/data test/features/todo test/features/category test/features/sync test/integration
```

- [ ] **步骤 4：清空默认示例代码**

把 `lib/main.dart` 替换为：

```dart
import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(home: Scaffold(body: SizedBox.shrink())));
}
```

删除 `test/widget_test.dart`：

```bash
rm test/widget_test.dart
```

- [ ] **步骤 5：验证**

```bash
flutter analyze
flutter test
```

预期：`analyze` 输出 `No issues found!`；`test` 输出 `No tests were found.`（此时还没有测试文件）。

- [ ] **步骤 6：提交**（需用户授权后执行）

```bash
git add -A
git commit -m "chore: 初始化 Flutter 工程骨架"
```

## 任务 2：Result 失败封装

**涉及文件：**
- 新建：`lib/core/result.dart`
- 测试：`test/core/result_test.dart`

**接口契约：**
- 消费：无
- 产出：
  - `sealed class Result<T>`，子类 `Success<T>(T value)`、`Failure<T>(Object error)`
  - `bool get isSuccess`
  - `T? get valueOrNull`
  - `R fold<R>({required R Function(T) onSuccess, required R Function(Object) onFailure})`

- [ ] **步骤 1：编写会失败的测试**

创建 `test/core/result_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/result.dart';

void main() {
  group('Result', () {
    test('Success 携带值并判定为成功', () {
      const result = Success<int>(42);
      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, 42);
    });

    test('Failure 不携带值并判定为失败', () {
      const result = Failure<int>('boom');
      expect(result.isSuccess, isFalse);
      expect(result.valueOrNull, isNull);
    });

    test('fold 在成功时走 onSuccess', () {
      const result = Success<int>(7);
      final out = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (e) => 'err:$e',
      );
      expect(out, 'ok:7');
    });

    test('fold 在失败时走 onFailure', () {
      const result = Failure<int>('boom');
      final out = result.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (e) => 'err:$e',
      );
      expect(out, 'err:boom');
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/core/result_test.dart
```

预期：FAIL — 编译错误 `Target of URI doesn't exist: 'package:wtnotes/core/result.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/core/result.dart`：

```dart
/// 统一的操作结果封装：成功携带值，失败携带错误对象。
sealed class Result<T> {
  const Result();

  bool get isSuccess => this is Success<T>;

  T? get valueOrNull => switch (this) {
        Success<T>(:final value) => value,
        Failure<T>() => null,
      };

  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(Object error) onFailure,
  }) =>
      switch (this) {
        Success<T>(:final value) => onSuccess(value),
        Failure<T>(:final error) => onFailure(error),
      };
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.error);
  final Object error;
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/core/result_test.dart
```

预期：PASS — `All tests passed!`，4 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/core/result.dart test/core/result_test.dart
git commit -m "feat(core): 添加 Result 失败封装"
```

## 任务 3：UUID v7 生成器

**涉及文件：**
- 新建：`lib/core/uuid_v7.dart`
- 测试：`test/core/uuid_v7_test.dart`

**接口契约：**
- 消费：无
- 产出：`class UuidV7 { static String generate({DateTime? now}); }`，返回 `8-4-4-4-12` 小写十六进制字符串，版本位为 7，变体位为 RFC 9562 规定的 `10`。

不依赖第三方 uuid 包：v7 生成逻辑简单，自实现可保证跨端一致且可测试。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/core/uuid_v7_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/uuid_v7.dart';

void main() {
  group('UuidV7', () {
    test('格式为 8-4-4-4-12 的小写十六进制', () {
      final id = UuidV7.generate();
      expect(
        id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('版本位为 7', () {
      final id = UuidV7.generate();
      expect(id[14], '7');
    });

    test('变体位落在 8、9、a、b', () {
      for (var i = 0; i < 50; i++) {
        final id = UuidV7.generate();
        expect('89ab'.contains(id[19]), isTrue, reason: 'id=$id');
      }
    });

    test('同一毫秒内生成的 id 字典序递增', () {
      final now = DateTime.utc(2026, 12, 23, 10, 0, 0);
      final ids = List.generate(20, (_) => UuidV7.generate(now: now));
      final sorted = List<String>.from(ids)..sort();
      expect(ids, equals(sorted));
    });

    test('时间更晚的 id 字典序更大', () {
      final earlier = UuidV7.generate(now: DateTime.utc(2026, 1, 1));
      final later = UuidV7.generate(now: DateTime.utc(2026, 12, 23));
      expect(earlier.compareTo(later) < 0, isTrue);
    });

    test('连续生成不重复', () {
      final ids = List.generate(1000, (_) => UuidV7.generate());
      expect(ids.toSet().length, 1000);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/core/uuid_v7_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/core/uuid_v7.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/core/uuid_v7.dart`：

```dart
import 'dart:math';
import 'dart:typed_data';

/// UUID v7 生成器（RFC 9562）。
///
/// 时间戳占前 48 位；同一毫秒内用 12 位单调计数器占据 rand_a，
/// 保证同毫秒内多次生成仍然字典序递增（RFC 9562 定义的 method 2）。
class UuidV7 {
  UuidV7._();

  static final Random _random = Random.secure();
  static int _lastMs = -1;
  static int _counter = 0;

  /// 生成一个 UUID v7 字符串。
  ///
  /// [now] 仅用于测试注入，默认取当前时间。
  static String generate({DateTime? now}) {
    final ms = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;

    if (ms == _lastMs) {
      _counter = (_counter + 1) & 0x0fff;
    } else {
      _lastMs = ms;
      _counter = 0;
    }

    final bytes = Uint8List(16);

    // 48 位时间戳，大端序
    bytes[0] = (ms >> 40) & 0xff;
    bytes[1] = (ms >> 32) & 0xff;
    bytes[2] = (ms >> 24) & 0xff;
    bytes[3] = (ms >> 16) & 0xff;
    bytes[4] = (ms >> 8) & 0xff;
    bytes[5] = ms & 0xff;

    // 12 位单调计数器写入 rand_a，高 4 位与版本位合并
    bytes[6] = 0x70 | ((_counter >> 8) & 0x0f);
    bytes[7] = _counter & 0xff;

    // 其余 8 字节随机
    for (var i = 8; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }

    // 变体位：第 9 字节高 2 位 = 10
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/core/uuid_v7_test.dart
```

预期：PASS — 6 个测试通过。

同毫秒内的字典序递增由 12 位单调计数器保证（计数器写入 `rand_a`），不是依赖随机位恰好有序。

- [ ] **步骤 5：提交**

```bash
git add lib/core/uuid_v7.dart test/core/uuid_v7_test.dart
git commit -m "feat(core): 添加 UUID v7 生成器"
```

## 任务 4：时间抽象与日期工具

**涉及文件：**
- 新建：`lib/core/clock.dart`
- 新建：`lib/core/app_date.dart`
- 测试：`test/core/app_date_test.dart`

**接口契约：**
- 消费：无
- 产出：
  - `abstract interface class Clock { DateTime now(); }`
  - `class SystemClock implements Clock`
  - `class FixedClock implements Clock`（测试用，构造参数 `DateTime fixed`）
  - `class AppDate` 静态方法：
    - `DateTime startOfDay(DateTime d)` → 当日零点
    - `bool isSameDay(DateTime a, DateTime b)`
    - `bool isOverdue(DateTime? dueDate, DateTime now)` → dueDate 非空且早于今天
    - `bool isDueToday(DateTime? dueDate, DateTime now)`
    - `String formatShort(DateTime d)` → `M月d日`
    - `String formatFull(DateTime d)` → `yyyy年M月d日`

- [ ] **步骤 1：编写会失败的测试**

创建 `test/core/app_date_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/core/clock.dart';

void main() {
  group('Clock', () {
    test('FixedClock 返回固定时间', () {
      final clock = FixedClock(DateTime(2026, 12, 23, 9, 30));
      expect(clock.now(), DateTime(2026, 12, 23, 9, 30));
    });

    test('SystemClock 返回当前时间', () {
      final before = DateTime.now();
      final now = const SystemClock().now();
      final after = DateTime.now();
      expect(now.isBefore(before), isFalse);
      expect(now.isAfter(after), isFalse);
    });
  });

  group('AppDate.startOfDay', () {
    test('抹掉时分秒毫秒', () {
      expect(
        AppDate.startOfDay(DateTime(2026, 12, 23, 14, 35, 12, 345)),
        DateTime(2026, 12, 23),
      );
    });
  });

  group('AppDate.isSameDay', () {
    test('同一天不同时刻为 true', () {
      expect(
        AppDate.isSameDay(
          DateTime(2026, 12, 23, 1),
          DateTime(2026, 12, 23, 23, 59),
        ),
        isTrue,
      );
    });

    test('跨天为 false', () {
      expect(
        AppDate.isSameDay(DateTime(2026, 12, 23), DateTime(2026, 12, 24)),
        isFalse,
      );
    });
  });

  group('AppDate 逾期判断', () {
    final now = DateTime(2026, 12, 23, 10);

    test('无截止日期不算逾期也不算今天到期', () {
      expect(AppDate.isOverdue(null, now), isFalse);
      expect(AppDate.isDueToday(null, now), isFalse);
    });

    test('昨天到期算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 22), now), isTrue);
      expect(AppDate.isDueToday(DateTime(2026, 12, 22), now), isFalse);
    });

    test('今天到期不算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 23), now), isFalse);
      expect(AppDate.isDueToday(DateTime(2026, 12, 23), now), isTrue);
    });

    test('明天到期不算逾期也不算今天到期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 24), now), isFalse);
      expect(AppDate.isDueToday(DateTime(2026, 12, 24), now), isFalse);
    });

    test('今天稍晚时刻的截止日期仍按天判断，不算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 23, 23, 59), now), isFalse);
    });
  });

  group('AppDate 格式化', () {
    test('formatShort 输出 M月d日', () {
      expect(AppDate.formatShort(DateTime(2026, 1, 5)), '1月5日');
      expect(AppDate.formatShort(DateTime(2026, 12, 23)), '12月23日');
    });

    test('formatFull 输出 yyyy年M月d日', () {
      expect(AppDate.formatFull(DateTime(2026, 1, 5)), '2026年1月5日');
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/core/app_date_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/core/app_date.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/core/clock.dart`：

```dart
/// 时间来源抽象。业务代码只依赖此接口，测试注入 [FixedClock]。
abstract interface class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

class FixedClock implements Clock {
  const FixedClock(this.fixed);

  final DateTime fixed;

  @override
  DateTime now() => fixed;
}
```

创建 `lib/core/app_date.dart`：

```dart
/// 日期工具。约定：截止日期只精确到日，统一按本地零点处理。
class AppDate {
  AppDate._();

  static DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 截止日期非空且早于今天。
  static bool isOverdue(DateTime? dueDate, DateTime now) {
    if (dueDate == null) return false;
    return startOfDay(dueDate).isBefore(startOfDay(now));
  }

  /// 截止日期非空且等于今天。
  static bool isDueToday(DateTime? dueDate, DateTime now) {
    if (dueDate == null) return false;
    return isSameDay(dueDate, now);
  }

  static String formatShort(DateTime d) => '${d.month}月${d.day}日';

  static String formatFull(DateTime d) => '${d.year}年${d.month}月${d.day}日';
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/core/app_date_test.dart
```

预期：PASS — 13 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/core/clock.dart lib/core/app_date.dart test/core/app_date_test.dart
git commit -m "feat(core): 添加时间抽象与日期工具"
```

## 任务 5：领域实体

**涉及文件：**
- 新建：`lib/features/todo/domain/todo_status.dart`
- 新建：`lib/features/todo/domain/todo_item.dart`
- 新建：`lib/features/category/domain/category.dart`
- 测试：`test/features/todo/todo_item_test.dart`
- 测试：`test/features/category/category_test.dart`

**接口契约：**
- 消费：任务 4 的 `AppDate`
- 产出：
  - `enum TodoStatus { active, done }`
  - `class TodoItem`：字段 `id, title, note, status, dueDate, categoryId, position, completedAt, createdAt, updatedAt, deletedAt`；getter `isCompleted`、`isDeleted`；`copyWith` 支持把 `note/dueDate/categoryId/completedAt/deletedAt` 显式置为 null；实现 `==` 与 `hashCode`
  - `class Category`：字段 `id, name, color, position, createdAt, updatedAt, deletedAt`；getter `isDeleted`；`copyWith`；实现 `==` 与 `hashCode`

**全局约束补充：** `dueDate` 一律为本地零点时间戳（由调用方用 `AppDate.startOfDay` 归一化后传入）。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/todo/todo_item_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

TodoItem sample() => TodoItem(
      id: 'id-1',
      title: '写周报',
      note: '周五前',
      status: TodoStatus.active,
      dueDate: DateTime(2026, 12, 25),
      categoryId: 'cat-1',
      position: 1024,
      completedAt: null,
      createdAt: DateTime(2026, 12, 23, 9),
      updatedAt: DateTime(2026, 12, 23, 9),
      deletedAt: null,
    );

void main() {
  group('TodoItem 状态', () {
    test('active 状态为未完成', () {
      expect(sample().isCompleted, isFalse);
    });

    test('done 状态为已完成', () {
      expect(sample().copyWith(status: TodoStatus.done).isCompleted, isTrue);
    });

    test('deletedAt 非空即为已删除', () {
      expect(sample().isDeleted, isFalse);
      expect(
        sample().copyWith(deletedAt: DateTime(2026, 12, 24)).isDeleted,
        isTrue,
      );
    });
  });

  group('TodoItem.copyWith', () {
    test('不传参数时字段全部保持', () {
      expect(sample().copyWith(), equals(sample()));
    });

    test('只修改传入的字段', () {
      final updated = sample().copyWith(title: '写月报', position: 2048);
      expect(updated.title, '写月报');
      expect(updated.position, 2048);
      expect(updated.note, '周五前');
      expect(updated.dueDate, DateTime(2026, 12, 25));
    });

    test('显式传 null 可清除 note', () {
      expect(sample().copyWith(note: null).note, isNull);
    });

    test('显式传 null 可清除 dueDate', () {
      expect(sample().copyWith(dueDate: null).dueDate, isNull);
    });

    test('显式传 null 可清除 categoryId', () {
      expect(sample().copyWith(categoryId: null).categoryId, isNull);
    });

    test('id 不可被 copyWith 修改', () {
      expect(sample().copyWith(id: 'other').id, 'id-1');
    });
  });

  group('TodoItem 相等性', () {
    test('字段相同的两个实例相等且 hashCode 相同', () {
      expect(sample(), equals(sample()));
      expect(sample().hashCode, sample().hashCode);
    });

    test('任一字段不同则不相等', () {
      expect(sample() == sample().copyWith(title: 'x'), isFalse);
    });
  });
}
```

创建 `test/features/category/category_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/domain/category.dart';

Category sample() => Category(
      id: 'cat-1',
      name: '工作',
      color: 0xFF4A90D9,
      position: 1024,
      createdAt: DateTime(2026, 12, 23, 9),
      updatedAt: DateTime(2026, 12, 23, 9),
      deletedAt: null,
    );

void main() {
  group('Category', () {
    test('deletedAt 为空时未删除', () {
      expect(sample().isDeleted, isFalse);
    });

    test('deletedAt 非空时已删除', () {
      expect(
        sample().copyWith(deletedAt: DateTime(2026, 12, 24)).isDeleted,
        isTrue,
      );
    });

    test('copyWith 不传参数时字段全部保持', () {
      expect(sample().copyWith(), equals(sample()));
    });

    test('copyWith 只修改传入字段', () {
      final updated = sample().copyWith(name: '学习', color: 0xFF7ED321);
      expect(updated.name, '学习');
      expect(updated.color, 0xFF7ED321);
      expect(updated.position, 1024);
    });

    test('字段相同的实例相等', () {
      expect(sample(), equals(sample()));
      expect(sample().hashCode, sample().hashCode);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/todo/todo_item_test.dart test/features/category/category_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/todo/domain/todo_item.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/features/todo/domain/todo_status.dart`：

```dart
enum TodoStatus {
  /// 待办
  active,

  /// 已完成
  done,
}
```

创建 `lib/features/todo/domain/todo_item.dart`：

```dart
import 'package:wtnotes/features/todo/domain/todo_status.dart';

const Object _unset = Object();

/// 待办事项实体。
///
/// [dueDate] 只精确到日，约定为本地零点；[deletedAt] 非空表示软删除。
class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    required this.status,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.dueDate,
    this.categoryId,
    this.completedAt,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? note;
  final TodoStatus status;
  final DateTime? dueDate;
  final String? categoryId;
  final int position;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isCompleted => status == TodoStatus.done;

  bool get isDeleted => deletedAt != null;

  /// 复制并修改字段。可空字段传入 `null` 表示显式清除，不传表示保持。
  TodoItem copyWith({
    String? title,
    Object? note = _unset,
    TodoStatus? status,
    Object? dueDate = _unset,
    Object? categoryId = _unset,
    int? position,
    Object? completedAt = _unset,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return TodoItem(
      id: id,
      title: title ?? this.title,
      note: identical(note, _unset) ? this.note : note as String?,
      status: status ?? this.status,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      categoryId:
          identical(categoryId, _unset) ? this.categoryId : categoryId as String?,
      position: position ?? this.position,
      completedAt: identical(completedAt, _unset)
          ? this.completedAt
          : completedAt as DateTime?,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TodoItem &&
          other.id == id &&
          other.title == title &&
          other.note == note &&
          other.status == status &&
          other.dueDate == dueDate &&
          other.categoryId == categoryId &&
          other.position == position &&
          other.completedAt == completedAt &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        note,
        status,
        dueDate,
        categoryId,
        position,
        completedAt,
        createdAt,
        updatedAt,
        deletedAt,
      );
}
```

创建 `lib/features/category/domain/category.dart`：

```dart
const Object _unset = Object();

/// 分类实体。[color] 为 ARGB 整数。
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.color,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final int color;
  final int position;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Category copyWith({
    String? name,
    int? color,
    int? position,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return Category(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      position: position ?? this.position,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Category &&
          other.id == id &&
          other.name == name &&
          other.color == color &&
          other.position == position &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, color, position, createdAt, updatedAt, deletedAt);
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/todo/todo_item_test.dart test/features/category/category_test.dart
```

预期：PASS — 14 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/features test/features
git commit -m "feat(domain): 添加 TodoItem 与 Category 实体"
```

## 任务 6：Repository 接口

**涉及文件：**
- 新建：`lib/features/todo/domain/todo_repository.dart`
- 新建：`lib/features/category/domain/category_repository.dart`

**接口契约：**
- 消费：任务 5 的 `TodoItem`、`Category`，任务 2 的 `Result`
- 产出：
  - `abstract interface class TodoRepository`
    - `Future<Result<List<TodoItem>>> listActive({String? categoryId, String? keyword})` — 按 `position` 升序
    - `Future<Result<List<TodoItem>>> listCompleted({String? categoryId, String? keyword})` — 按 `completed_at` 降序
    - `Future<Result<TodoItem>> getById(String id)`
    - `Future<Result<TodoItem>> create({required String title, String? note, DateTime? dueDate, String? categoryId})`
    - `Future<Result<TodoItem>> update(TodoItem item)`
    - `Future<Result<TodoItem>> complete(String id)`
    - `Future<Result<TodoItem>> reopen(String id)`
    - `Future<Result<void>> softDelete(String id)`
    - `Future<Result<void>> clearCompleted()`
    - `Future<Result<void>> moveActive({required String id, required int newIndex})`
  - `abstract interface class CategoryRepository`
    - `Future<Result<List<Category>>> list()`
    - `Future<Result<Category>> create({required String name, required int color})`
    - `Future<Result<Category>> update(Category category)`
    - `Future<Result<void>> softDelete(String id)`
    - `Future<Result<void>> seedDefaults()`

**语义约定：**
- `keyword` 对 `title` 与 `note` 做大小写不敏感的包含匹配；`categoryId` 为 null 表示不限分类
- `moveActive` 的 `newIndex` 作用于**完整活跃列表**（不含筛选），因为筛选激活时 UI 禁用拖拽
- `reopen` 恢复 `status = active`、清除 `completed_at`，保留原 `position`
- `softDelete` 分类时**不修改**任何待办项的 `category_id`；已删除分类下的待办在 UI 上按「无分类」展示
- `seedDefaults` 幂等：已存在任何未删除分类时不写入

本任务无可测行为，验收标准为静态分析通过。

- [ ] **步骤 1：编写接口**

创建 `lib/features/todo/domain/todo_repository.dart`：

```dart
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 待办事项仓储接口。UI 与用例只依赖此接口，不感知存储实现。
abstract interface class TodoRepository {
  /// 未完成事项，按 position 升序。[categoryId] 与 [keyword] 均为可选过滤条件。
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  });

  /// 已完成事项，按完成时间降序。
  Future<Result<List<TodoItem>>> listCompleted({
    String? categoryId,
    String? keyword,
  });

  Future<Result<TodoItem>> getById(String id);

  /// 新增事项，position 追加到活跃列表末尾。
  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
  });

  /// 更新标题、备注、截止日期、分类。[item] 的 updatedAt 由实现覆盖为当前时间。
  Future<Result<TodoItem>> update(TodoItem item);

  Future<Result<TodoItem>> complete(String id);

  /// 撤销完成，事项回到原 position。
  Future<Result<TodoItem>> reopen(String id);

  Future<Result<void>> softDelete(String id);

  /// 软删除全部已完成事项。
  Future<Result<void>> clearCompleted();

  /// 在完整活跃列表中把 [id] 移动到 [newIndex] 位置。
  Future<Result<void>> moveActive({required String id, required int newIndex});
}
```

创建 `lib/features/category/domain/category_repository.dart`：

```dart
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category.dart';

/// 分类仓储接口。
abstract interface class CategoryRepository {
  /// 未删除分类，按 position 升序。
  Future<Result<List<Category>>> list();

  Future<Result<Category>> create({required String name, required int color});

  /// 更新名称与颜色。[category] 的 updatedAt 由实现覆盖为当前时间。
  Future<Result<Category>> update(Category category);

  /// 软删除分类，不影响关联的待办事项。
  Future<Result<void>> softDelete(String id);

  /// 写入预设分类；已有未删除分类时不做任何事。
  Future<Result<void>> seedDefaults();
}
```

- [ ] **步骤 2：静态分析**

```bash
flutter analyze
```

预期：`No issues found!`。

- [ ] **步骤 3：提交**

```bash
git add lib/features/todo/domain/todo_repository.dart lib/features/category/domain/category_repository.dart
git commit -m "feat(domain): 添加待办与分类仓储接口"
```

## 任务 7：数据库连接与建表

**涉及文件：**
- 新建：`lib/data/app_database.dart`
- 测试：`test/data/app_database_test.dart`

**接口契约：**
- 消费：无
- 产出：
  - `class AppDatabase`
    - `static const int schemaVersion = 1`
    - `static const String defaultFileName = 'wtnotes.db'`
    - `static Future<Database> open({String? path, DatabaseFactory? factory})`
  - 表：`todo_items`、`categories`、`reminder_schedules`、`change_log`
  - 索引：`idx_todo_active`、`idx_todo_category`、`idx_change_log_seq`

**全局约束补充：** 默认 factory 为 `sqflite` 的 `databaseFactory`；Windows 端在阶段 4 由启动代码注入 `databaseFactoryFfi`；测试显式注入 `databaseFactoryFfi`。本任务只使用 `sqflite_common/sqlite_api.dart` 的类型，不直接 import `sqflite` 或 `sqflite_common_ffi`。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/data/app_database_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<Database> openMemory() =>
      AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);

  test('建表包含四张业务表', () async {
    final db = await openMemory();
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((r) => r['name'] as String).toSet();
    expect(
      names,
      containsAll([
        'todo_items',
        'categories',
        'reminder_schedules',
        'change_log',
      ]),
    );
    await db.close();
  });

  test('建立三个索引', () async {
    final db = await openMemory();
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    final names = rows.map((r) => r['name'] as String).toSet();
    expect(
      names,
      containsAll(['idx_todo_active', 'idx_todo_category', 'idx_change_log_seq']),
    );
    await db.close();
  });

  test('change_log 的 seq 自增且不重复', () async {
    final db = await openMemory();
    await db.insert('change_log', {
      'entity_type': 'todo',
      'entity_id': 'a',
      'op': 'insert',
      'updated_at': 1,
    });
    await db.insert('change_log', {
      'entity_type': 'todo',
      'entity_id': 'b',
      'op': 'insert',
      'updated_at': 2,
    });
    final rows = await db.query('change_log', orderBy: 'seq ASC');
    expect(rows.length, 2);
    expect(rows[0]['seq'], 1);
    expect(rows[1]['seq'], 2);
    await db.close();
  });

  test('todo_items 的 status 默认值为 0', () async {
    final db = await openMemory();
    await db.insert('todo_items', {
      'id': 't1',
      'title': 'x',
      'status': 0,
      'position': 1024,
      'created_at': 1,
      'updated_at': 1,
    });
    final rows = await db.query('todo_items', where: 'id = ?', whereArgs: ['t1']);
    expect(rows.single['status'], 0);
    await db.close();
  });

  test('打开的数据库版本为 schemaVersion', () async {
    final db = await openMemory();
    expect(await db.getVersion(), AppDatabase.schemaVersion);
    await db.close();
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/data/app_database_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/data/app_database.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/data/app_database.dart`：

```dart
import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqlite_api.dart';

/// 数据库连接与 schema 管理。
class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 1;
  static const String defaultFileName = 'wtnotes.db';

  /// 打开数据库。[path] 与 [factory] 缺省时使用 sqflite 默认实现与默认目录。
  static Future<Database> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final resolved =
        path ?? p.join(await f.getDatabasesPath(), defaultFileName);
    return f.openDatabase(
      resolved,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async => _createSchema(db),
        onUpgrade: _migrate,
      ),
    );
  }

  static Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE todo_items (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        note TEXT,
        status INTEGER NOT NULL DEFAULT 0,
        due_date INTEGER,
        category_id TEXT,
        position INTEGER NOT NULL,
        completed_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_todo_active ON todo_items(deleted_at, status, position)',
    );
    await db.execute(
      'CREATE INDEX idx_todo_category ON todo_items(category_id)',
    );

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        position INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE reminder_schedules (
        id TEXT PRIMARY KEY,
        time_of_day TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE change_log (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        op TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_change_log_seq ON change_log(seq)');
  }

  /// 迁移脚本。新增 schema 版本时在此按版本号追加分支。
  static Future<void> _migrate(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    // schemaVersion 1 为首个版本，暂无迁移步骤。
  }
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/data/app_database_test.dart
```

预期：PASS — 5 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/data/app_database.dart test/data/app_database_test.dart
git commit -m "feat(data): 添加数据库连接与 schema"
```

## 任务 8：稀疏排序算法

**涉及文件：**
- 新建：`lib/data/position_helper.dart`
- 测试：`test/data/position_helper_test.dart`

**接口契约：**
- 消费：无
- 产出：`class PositionHelper`
  - `static const int gap = 1024`
  - `static int append(int? currentMax)` — 无项时返回 `gap`，否则 `currentMax + gap`
  - `static int? between(int? before, int? after)` — 两邻居中点；返回 null 表示间隔不足，调用方必须重排
  - `static List<int> rebalanced(int count)` — 生成 `[gap, 2*gap, ..., count*gap]`

**语义约定：** `before` 为 null 表示插到列表最前，`after` 为 null 表示追加到末尾，两者都为 null 表示空列表。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/data/position_helper_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/data/position_helper.dart';

void main() {
  group('PositionHelper.append', () {
    test('空列表返回 gap', () {
      expect(PositionHelper.append(null), 1024);
    });

    test('有项时返回最大值加 gap', () {
      expect(PositionHelper.append(1024), 2048);
      expect(PositionHelper.append(5000), 6024);
    });
  });

  group('PositionHelper.between', () {
    test('前后都为空时返回 gap', () {
      expect(PositionHelper.between(null, null), 1024);
    });

    test('after 为空表示追加，返回 before 加 gap', () {
      expect(PositionHelper.between(1024, null), 2048);
    });

    test('before 为空表示插到最前，返回 after 的一半向下取整', () {
      expect(PositionHelper.between(null, 1024), 512);
      expect(PositionHelper.between(null, 3), 1);
    });

    test('两者都有时返回中点向下取整', () {
      expect(PositionHelper.between(1024, 2048), 1536);
      expect(PositionHelper.between(0, 3), 1);
    });

    test('间隔为 1 时返回 null 表示需要重排', () {
      expect(PositionHelper.between(1024, 1025), isNull);
    });

    test('间隔为 2 时仍可取中点', () {
      expect(PositionHelper.between(1024, 1026), 1025);
    });

    test('after 小于等于 before 时返回 null', () {
      expect(PositionHelper.between(2048, 1024), isNull);
      expect(PositionHelper.between(1024, 1024), isNull);
    });

    test('before 为空且 after 为 1 时返回 null', () {
      expect(PositionHelper.between(null, 1), isNull);
    });

    test('before 为空且 after 为 2 时可取中点', () {
      expect(PositionHelper.between(null, 2), 1);
    });
  });

  group('PositionHelper.rebalanced', () {
    test('按 gap 递增生成 position', () {
      expect(PositionHelper.rebalanced(3), [1024, 2048, 3072]);
    });

    test('数量为 0 时返回空列表', () {
      expect(PositionHelper.rebalanced(0), isEmpty);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/data/position_helper_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/data/position_helper.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/data/position_helper.dart`：

```dart
/// 稀疏排序算法：相邻项之间保留 [gap] 的间隔，插入时取中点，
/// 间隔耗尽时由调用方触发一次整体重排。
class PositionHelper {
  PositionHelper._();

  static const int gap = 1024;

  /// 追加到末尾的 position。
  static int append(int? currentMax) => (currentMax ?? 0) + gap;

  /// 取 [before] 与 [after] 之间的中点。
  ///
  /// [before] 为 null 表示插到最前，[after] 为 null 表示追加。
  /// 间隔不足时返回 null，调用方必须先整体重排。
  static int? between(int? before, int? after) {
    if (before == null && after == null) return gap;
    if (after == null) return before! + gap;
    if (before == null) {
      if (after < 2) return null;
      return after ~/ 2;
    }
    if (after - before < 2) return null;
    return before + (after - before) ~/ 2;
  }

  /// 整体重排后的 position 序列，保持原有顺序。
  static List<int> rebalanced(int count) =>
      List.generate(count, (i) => (i + 1) * gap);
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/data/position_helper_test.dart
```

预期：PASS — 13 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/data/position_helper.dart test/data/position_helper_test.dart
git commit -m "feat(data): 添加稀疏排序算法"
```

## 任务 9：变更日志

**涉及文件：**
- 新建：`lib/features/sync/data/change_op.dart`
- 新建：`lib/features/sync/data/change_log_entry.dart`
- 新建：`lib/features/sync/data/change_log_dao.dart`
- 测试：`test/features/sync/change_log_dao_test.dart`

**接口契约：**
- 消费：任务 7 的 `AppDatabase`
- 产出：
  - `enum ChangeEntity { todo, category, reminder }`
  - `enum ChangeOp { insert, update, delete }`
  - `class ChangeLogEntry { int seq; ChangeEntity entity; String entityId; ChangeOp op; DateTime updatedAt; }`
  - `class ChangeLogDao`
    - `Future<void> append(DatabaseExecutor db, {required ChangeEntity entity, required String entityId, required ChangeOp op, required DateTime updatedAt})`
    - `Future<List<ChangeLogEntry>> listAll(Database db)`
    - `Future<int> maxSeq(Database db)`

**语义约定：** 枚举以名称字符串（`todo`/`insert` 等）落库；`append` 接收 `DatabaseExecutor` 以便在业务事务内调用。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/sync/change_log_dao_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  const dao = ChangeLogDao();
  late Database db;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async => db.close());

  test('空表时 maxSeq 为 0 且 listAll 为空', () async {
    expect(await dao.maxSeq(db), 0);
    expect(await dao.listAll(db), isEmpty);
  });

  test('append 后可读回完整字段', () async {
    await dao.append(
      db,
      entity: ChangeEntity.todo,
      entityId: 't1',
      op: ChangeOp.insert,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(1000),
    );

    final entries = await dao.listAll(db);
    expect(entries.length, 1);
    expect(entries.single.seq, 1);
    expect(entries.single.entity, ChangeEntity.todo);
    expect(entries.single.entityId, 't1');
    expect(entries.single.op, ChangeOp.insert);
    expect(entries.single.updatedAt.millisecondsSinceEpoch, 1000);
  });

  test('多次 append 的 seq 严格递增', () async {
    for (var i = 0; i < 3; i++) {
      await dao.append(
        db,
        entity: ChangeEntity.category,
        entityId: 'c$i',
        op: ChangeOp.update,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(2000 + i),
      );
    }

    final entries = await dao.listAll(db);
    expect(entries.map((e) => e.seq), [1, 2, 3]);
    expect(await dao.maxSeq(db), 3);
  });

  test('可在事务内 append', () async {
    await db.transaction((txn) async {
      await dao.append(
        txn,
        entity: ChangeEntity.reminder,
        entityId: 'r1',
        op: ChangeOp.delete,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(3000),
      );
    });

    expect((await dao.listAll(db)).single.op, ChangeOp.delete);
  });

  test('事务回滚时日志一并回滚', () async {
    await expectLater(
      db.transaction((txn) async {
        await dao.append(
          txn,
          entity: ChangeEntity.todo,
          entityId: 't9',
          op: ChangeOp.insert,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(4000),
        );
        throw StateError('boom');
      }),
      throwsStateError,
    );

    expect(await dao.listAll(db), isEmpty);
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/sync/change_log_dao_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/sync/data/change_log_dao.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/features/sync/data/change_op.dart`：

```dart
/// 发生变更的实体类型。
enum ChangeEntity {
  todo,
  category,
  reminder;

  static ChangeEntity fromWire(String value) =>
      ChangeEntity.values.firstWhere((e) => e.name == value);
}

/// 变更操作类型。
enum ChangeOp {
  insert,
  update,
  delete;

  static ChangeOp fromWire(String value) =>
      ChangeOp.values.firstWhere((e) => e.name == value);
}
```

创建 `lib/features/sync/data/change_log_entry.dart`：

```dart
import 'package:wtnotes/features/sync/data/change_op.dart';

/// 一条变更记录。seq 单调递增，作为未来增量同步的游标。
class ChangeLogEntry {
  const ChangeLogEntry({
    required this.seq,
    required this.entity,
    required this.entityId,
    required this.op,
    required this.updatedAt,
  });

  final int seq;
  final ChangeEntity entity;
  final String entityId;
  final ChangeOp op;
  final DateTime updatedAt;
}
```

创建 `lib/features/sync/data/change_log_dao.dart`：

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/sync/data/change_log_entry.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

/// 变更日志数据访问。所有业务写入必须在同一事务内调用 [append]。
class ChangeLogDao {
  const ChangeLogDao();

  Future<void> append(
    DatabaseExecutor db, {
    required ChangeEntity entity,
    required String entityId,
    required ChangeOp op,
    required DateTime updatedAt,
  }) async {
    await db.insert('change_log', {
      'entity_type': entity.name,
      'entity_id': entityId,
      'op': op.name,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    });
  }

  Future<List<ChangeLogEntry>> listAll(Database db) async {
    final rows = await db.query('change_log', orderBy: 'seq ASC');
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<int> maxSeq(Database db) async {
    final rows = await db.rawQuery('SELECT MAX(seq) AS m FROM change_log');
    return (rows.first['m'] as int?) ?? 0;
  }

  ChangeLogEntry _fromRow(Map<String, Object?> row) => ChangeLogEntry(
        seq: row['seq']! as int,
        entity: ChangeEntity.fromWire(row['entity_type']! as String),
        entityId: row['entity_id']! as String,
        op: ChangeOp.fromWire(row['op']! as String),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      );
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/sync/change_log_dao_test.dart
```

预期：PASS — 5 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/features/sync test/features/sync
git commit -m "feat(sync): 添加变更日志"
```

## 任务 10：实体与数据行映射

**涉及文件：**
- 新建：`lib/features/todo/data/todo_mapper.dart`
- 新建：`lib/features/category/data/category_mapper.dart`
- 测试：`test/features/todo/todo_mapper_test.dart`
- 测试：`test/features/category/category_mapper_test.dart`

**接口契约：**
- 消费：任务 5 的实体
- 产出：
  - `class TodoMapper { static TodoItem fromRow(Map<String, Object?> row); static Map<String, Object?> toRow(TodoItem item); }`
  - `class CategoryMapper { static Category fromRow(Map<String, Object?> row); static Map<String, Object?> toRow(Category category); }`

**语义约定：** 时间字段存毫秒 epoch（INTEGER），读回用 `DateTime.fromMillisecondsSinceEpoch`（本地时区）；`status` 存 `0`（active）/ `1`（done）。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/todo/todo_mapper_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/todo/data/todo_mapper.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

TodoItem full() => TodoItem(
      id: 't1',
      title: '写周报',
      note: '周五前',
      status: TodoStatus.done,
      dueDate: DateTime(2026, 12, 25),
      categoryId: 'c1',
      position: 2048,
      completedAt: DateTime(2026, 12, 23, 18, 30),
      createdAt: DateTime(2026, 12, 20, 9),
      updatedAt: DateTime(2026, 12, 23, 18, 30),
      deletedAt: DateTime(2026, 12, 24, 8),
    );

void main() {
  group('TodoMapper', () {
    test('toRow 后 fromRow 往返得到相等实体', () {
      expect(TodoMapper.fromRow(TodoMapper.toRow(full())), equals(full()));
    });

    test('可空字段为 null 时往返保持 null', () {
      final sparse = TodoItem(
        id: 't2',
        title: '买牛奶',
        status: TodoStatus.active,
        position: 1024,
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
      );
      final row = TodoMapper.toRow(sparse);
      expect(row['note'], isNull);
      expect(row['due_date'], isNull);
      expect(row['category_id'], isNull);
      expect(row['completed_at'], isNull);
      expect(row['deleted_at'], isNull);
      expect(TodoMapper.fromRow(row), equals(sparse));
    });

    test('active 落库为 0，done 落库为 1', () {
      expect(TodoMapper.toRow(full())['status'], 1);
      expect(
        TodoMapper.toRow(full().copyWith(status: TodoStatus.active))['status'],
        0,
      );
    });

    test('dueDate 落库为本地零点的时间戳', () {
      final row = TodoMapper.toRow(full());
      expect(row['due_date'], DateTime(2026, 12, 25).millisecondsSinceEpoch);
    });
  });
}
```

创建 `test/features/category/category_mapper_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/data/category_mapper.dart';
import 'package:wtnotes/features/category/domain/category.dart';

void main() {
  group('CategoryMapper', () {
    test('往返得到相等实体', () {
      final category = Category(
        id: 'c1',
        name: '工作',
        color: 0xFF4A90D9,
        position: 1024,
        createdAt: DateTime(2026, 12, 23, 9),
        updatedAt: DateTime(2026, 12, 23, 9),
      );
      expect(
        CategoryMapper.fromRow(CategoryMapper.toRow(category)),
        equals(category),
      );
    });

    test('color 按整数无损往返', () {
      final category = Category(
        id: 'c2',
        name: '学习',
        color: 0xFFF5A623,
        position: 2048,
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
        deletedAt: DateTime(2026, 12, 24),
      );
      final row = CategoryMapper.toRow(category);
      expect(row['color'], 0xFFF5A623);
      expect(row['deleted_at'], DateTime(2026, 12, 24).millisecondsSinceEpoch);
      expect(CategoryMapper.fromRow(row), equals(category));
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/todo/todo_mapper_test.dart test/features/category/category_mapper_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/todo/data/todo_mapper.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/features/todo/data/todo_mapper.dart`：

```dart
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

/// [TodoItem] 与数据库行之间的映射。
class TodoMapper {
  TodoMapper._();

  static TodoItem fromRow(Map<String, Object?> row) => TodoItem(
        id: row['id']! as String,
        title: row['title']! as String,
        note: row['note'] as String?,
        status: (row['status']! as int) == 1
            ? TodoStatus.done
            : TodoStatus.active,
        dueDate: _toDate(row['due_date']),
        categoryId: row['category_id'] as String?,
        position: row['position']! as int,
        completedAt: _toDate(row['completed_at']),
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
        deletedAt: _toDate(row['deleted_at']),
      );

  static Map<String, Object?> toRow(TodoItem item) => {
        'id': item.id,
        'title': item.title,
        'note': item.note,
        'status': item.status == TodoStatus.done ? 1 : 0,
        'due_date': item.dueDate?.millisecondsSinceEpoch,
        'category_id': item.categoryId,
        'position': item.position,
        'completed_at': item.completedAt?.millisecondsSinceEpoch,
        'created_at': item.createdAt.millisecondsSinceEpoch,
        'updated_at': item.updatedAt.millisecondsSinceEpoch,
        'deleted_at': item.deletedAt?.millisecondsSinceEpoch,
      };

  static DateTime? _toDate(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value as int);
}
```

创建 `lib/features/category/data/category_mapper.dart`：

```dart
import 'package:wtnotes/features/category/domain/category.dart';

/// [Category] 与数据库行之间的映射。
class CategoryMapper {
  CategoryMapper._();

  static Category fromRow(Map<String, Object?> row) => Category(
        id: row['id']! as String,
        name: row['name']! as String,
        color: row['color']! as int,
        position: row['position']! as int,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
        deletedAt: row['deleted_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['deleted_at']! as int),
      );

  static Map<String, Object?> toRow(Category category) => {
        'id': category.id,
        'name': category.name,
        'color': category.color,
        'position': category.position,
        'created_at': category.createdAt.millisecondsSinceEpoch,
        'updated_at': category.updatedAt.millisecondsSinceEpoch,
        'deleted_at': category.deletedAt?.millisecondsSinceEpoch,
      };
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/todo/todo_mapper_test.dart test/features/category/category_mapper_test.dart
```

预期：PASS — 6 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/features/todo/data/todo_mapper.dart lib/features/category/data/category_mapper.dart test/features/todo/todo_mapper_test.dart test/features/category/category_mapper_test.dart
git commit -m "feat(data): 添加实体与数据行映射"
```

## 任务 11：分类仓储实现

**涉及文件：**
- 新建：`lib/core/app_exception.dart`
- 新建：`lib/data/seed.dart`
- 新建：`lib/features/category/data/category_dao.dart`
- 新建：`lib/features/category/data/category_repository_impl.dart`
- 测试：`test/features/category/category_repository_impl_test.dart`

**接口契约：**
- 消费：任务 6 的 `CategoryRepository`、任务 7 的 `AppDatabase`、任务 8 的 `PositionHelper`、任务 9 的 `ChangeLogDao`、任务 10 的 `CategoryMapper`、任务 3 的 `UuidV7`、任务 4 的 `Clock`
- 产出：
  - `class NotFoundException implements Exception { final String message; }`
  - `class InvalidArgumentException implements Exception { final String message; }`
  - `class DefaultCategories { static const List<({String name, int color})> values; }`
  - `class CategoryDao`：方法 `queryActive`、`findById`、`maxPosition`、`countActive`、`insertRow`、`updateRow`、`softDeleteRow`，首参数均为 `DatabaseExecutor`
  - `class CategoryRepositoryImpl implements CategoryRepository`，构造参数 `{required Database db, required Clock clock, CategoryDao dao = const CategoryDao(), ChangeLogDao changeLogDao = const ChangeLogDao()}`

**语义约定：** 每个写操作在单事务内完成业务写入与 `change_log` 追加；`create` 的 `name` 去空格后不能为空。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/category/category_repository_impl_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/data/seed.dart';
import 'package:wtnotes/features/category/data/category_repository_impl.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  late Database db;
  late CategoryRepositoryImpl repo;
  late ChangeLogDao changeLogDao;
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    changeLogDao = const ChangeLogDao();
    repo = CategoryRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<Category> createOne({String name = '工作', int color = 0xFF4A90D9}) async {
    final result = await repo.create(name: name, color: color);
    return result.valueOrNull!;
  }

  group('seedDefaults', () {
    test('写入预设分类', () async {
      expect((await repo.seedDefaults()).isSuccess, isTrue);
      final list = (await repo.list()).valueOrNull!;
      expect(list.map((c) => c.name), ['工作', '生活', '学习']);
      expect(list.map((c) => c.position), [1024, 2048, 3072]);
      expect(list.first.color, DefaultCategories.values.first.color);
    });

    test('重复调用不产生重复数据', () async {
      await repo.seedDefaults();
      await repo.seedDefaults();
      expect((await repo.list()).valueOrNull!.length, 3);
    });

    test('已有分类时不做任何事', () async {
      await createOne(name: '自定义');
      await repo.seedDefaults();
      final list = (await repo.list()).valueOrNull!;
      expect(list.map((c) => c.name), ['自定义']);
    });
  });

  group('create', () {
    test('返回带 id 与时间戳的分类，position 追加', () async {
      final first = await createOne();
      final second = await createOne(name: '生活', color: 0xFF7ED321);

      expect(first.id, isNotEmpty);
      expect(first.createdAt, now);
      expect(first.updatedAt, now);
      expect(first.position, 1024);
      expect(second.position, 2048);
    });

    test('名称去空格后为空时失败', () async {
      final result = await repo.create(name: '   ', color: 0xFF4A90D9);
      expect(result.isSuccess, isFalse);
      expect(result.fold(onSuccess: (_) => null, onFailure: (e) => e),
          isA<InvalidArgumentException>());
    });

    test('名称前后空格被去除', () async {
      final result = await repo.create(name: '  工作  ', color: 0xFF4A90D9);
      expect(result.valueOrNull!.name, '工作');
    });

    test('写入一条 insert 变更日志', () async {
      final created = await createOne();
      final logs = await changeLogDao.listAll(db);
      expect(logs.length, 1);
      expect(logs.single.entity, ChangeEntity.category);
      expect(logs.single.entityId, created.id);
      expect(logs.single.op, ChangeOp.insert);
    });
  });

  group('update', () {
    test('更新名称与颜色并刷新 updatedAt', () async {
      final created = await createOne();
      final later = CategoryRepositoryImpl(
        db: db,
        clock: FixedClock(now.add(const Duration(hours: 1))),
      );

      final updated = (await later.update(
        created.copyWith(name: '学习', color: 0xFFF5A623),
      )).valueOrNull!;

      expect(updated.name, '学习');
      expect(updated.color, 0xFFF5A623);
      expect(updated.updatedAt, now.add(const Duration(hours: 1)));
      expect(updated.createdAt, now);
      expect((await later.list()).valueOrNull!.single.name, '学习');
    });

    test('更新不存在的分类返回 NotFoundException', () async {
      final result = await repo.update(
        Category(
          id: 'missing',
          name: 'x',
          color: 0xFF000000,
          position: 1024,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<NotFoundException>(),
      );
    });
  });

  group('softDelete', () {
    test('删除后不出现在列表中', () async {
      final created = await createOne();
      expect((await repo.softDelete(created.id)).isSuccess, isTrue);
      expect((await repo.list()).valueOrNull, isEmpty);
    });

    test('删除后数据库中记录仍在且 deleted_at 非空', () async {
      final created = await createOne();
      await repo.softDelete(created.id);
      final rows = await db.query(
        'categories',
        where: 'id = ?',
        whereArgs: [created.id],
      );
      expect(rows.single['deleted_at'], now.millisecondsSinceEpoch);
    });

    test('删除不存在的分类返回 NotFoundException', () async {
      final result = await repo.softDelete('missing');
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<NotFoundException>(),
      );
    });

    test('写入一条 delete 变更日志', () async {
      final created = await createOne();
      await repo.softDelete(created.id);
      final logs = await changeLogDao.listAll(db);
      expect(logs.last.op, ChangeOp.delete);
      expect(logs.last.entityId, created.id);
    });
  });

  group('list', () {
    test('按 position 升序且不含已删除', () async {
      final a = await createOne(name: 'A');
      final b = await createOne(name: 'B');
      await createOne(name: 'C');
      await repo.softDelete(b.id);

      final list = (await repo.list()).valueOrNull!;
      expect(list.map((c) => c.name), ['A', 'C']);
      expect(list.first.id, a.id);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/category/category_repository_impl_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/category/data/category_repository_impl.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/core/app_exception.dart`：

```dart
/// 目标实体不存在。
class NotFoundException implements Exception {
  const NotFoundException(this.message);

  final String message;

  @override
  String toString() => 'NotFoundException: $message';
}

/// 调用方传入的参数不合法。
class InvalidArgumentException implements Exception {
  const InvalidArgumentException(this.message);

  final String message;

  @override
  String toString() => 'InvalidArgumentException: $message';
}
```

创建 `lib/data/seed.dart`：

```dart
/// 预设数据。
class DefaultCategories {
  DefaultCategories._();

  static const List<({String name, int color})> values = [
    (name: '工作', color: 0xFF4A90D9),
    (name: '生活', color: 0xFF7ED321),
    (name: '学习', color: 0xFFF5A623),
  ];
}
```

创建 `lib/features/category/data/category_dao.dart`：

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/category/data/category_mapper.dart';
import 'package:wtnotes/features/category/domain/category.dart';

/// 分类表数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class CategoryDao {
  const CategoryDao();

  Future<List<Category>> queryActive(DatabaseExecutor db) async {
    final rows = await db.query(
      'categories',
      where: 'deleted_at IS NULL',
      orderBy: 'position ASC, created_at ASC, id ASC',
    );
    return rows.map(CategoryMapper.fromRow).toList(growable: false);
  }

  Future<Category?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : CategoryMapper.fromRow(rows.first);
  }

  Future<int> maxPosition(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT MAX(position) AS m FROM categories WHERE deleted_at IS NULL',
    );
    return (rows.first['m'] as int?) ?? 0;
  }

  Future<int> countActive(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM categories WHERE deleted_at IS NULL',
    );
    return rows.first['c']! as int;
  }

  Future<void> insertRow(DatabaseExecutor db, Category category) async {
    await db.insert('categories', CategoryMapper.toRow(category));
  }

  Future<int> updateRow(DatabaseExecutor db, Category category) async {
    return db.update(
      'categories',
      CategoryMapper.toRow(category),
      where: 'id = ?',
      whereArgs: [category.id],
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'categories',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }
}
```

创建 `lib/features/category/data/category_repository_impl.dart`：

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/core/uuid_v7.dart';
import 'package:wtnotes/data/position_helper.dart';
import 'package:wtnotes/data/seed.dart';
import 'package:wtnotes/features/category/data/category_dao.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

class CategoryRepositoryImpl implements CategoryRepository {
  CategoryRepositoryImpl({
    required Database db,
    required Clock clock,
    CategoryDao dao = const CategoryDao(),
    ChangeLogDao changeLogDao = const ChangeLogDao(),
  })  : _db = db,
        _clock = clock,
        _dao = dao,
        _changeLogDao = changeLogDao;

  final Database _db;
  final Clock _clock;
  final CategoryDao _dao;
  final ChangeLogDao _changeLogDao;

  @override
  Future<Result<List<Category>>> list() =>
      _guard(() async => _dao.queryActive(_db));

  @override
  Future<Result<Category>> create({
    required String name,
    required int color,
  }) =>
      _guard(() async {
        final trimmed = name.trim();
        if (trimmed.isEmpty) {
          throw const InvalidArgumentException('分类名称不能为空');
        }
        final now = _clock.now();
        return _db.transaction((txn) async {
          final category = Category(
            id: UuidV7.generate(now: now),
            name: trimmed,
            color: color,
            position: PositionHelper.append(await _dao.maxPosition(txn)),
            createdAt: now,
            updatedAt: now,
          );
          await _dao.insertRow(txn, category);
          await _changeLogDao.append(
            txn,
            entity: ChangeEntity.category,
            entityId: category.id,
            op: ChangeOp.insert,
            updatedAt: now,
          );
          return category;
        });
      });

  @override
  Future<Result<Category>> update(Category category) => _guard(() async {
        final now = _clock.now();
        return _db.transaction((txn) async {
          final existing = await _dao.findById(txn, category.id);
          if (existing == null || existing.isDeleted) {
            throw NotFoundException('分类不存在: ${category.id}');
          }
          final updated = category.copyWith(updatedAt: now);
          await _dao.updateRow(txn, updated);
          await _changeLogDao.append(
            txn,
            entity: ChangeEntity.category,
            entityId: updated.id,
            op: ChangeOp.update,
            updatedAt: now,
          );
          return updated;
        });
      });

  @override
  Future<Result<void>> softDelete(String id) => _guard(() async {
        final now = _clock.now();
        await _db.transaction((txn) async {
          final existing = await _dao.findById(txn, id);
          if (existing == null || existing.isDeleted) {
            throw NotFoundException('分类不存在: $id');
          }
          await _dao.softDeleteRow(txn, id: id, at: now);
          await _changeLogDao.append(
            txn,
            entity: ChangeEntity.category,
            entityId: id,
            op: ChangeOp.delete,
            updatedAt: now,
          );
        });
      });

  @override
  Future<Result<void>> seedDefaults() => _guard(() async {
        final now = _clock.now();
        await _db.transaction((txn) async {
          if (await _dao.countActive(txn) > 0) return;
          final base = await _dao.maxPosition(txn);
          for (var i = 0; i < DefaultCategories.values.length; i++) {
            final preset = DefaultCategories.values[i];
            final category = Category(
              id: UuidV7.generate(now: now),
              name: preset.name,
              color: preset.color,
              position: base + (i + 1) * PositionHelper.gap,
              createdAt: now,
              updatedAt: now,
            );
            await _dao.insertRow(txn, category);
            await _changeLogDao.append(
              txn,
              entity: ChangeEntity.category,
              entityId: category.id,
              op: ChangeOp.insert,
              updatedAt: now,
            );
          }
        });
      });

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/category/category_repository_impl_test.dart
```

预期：PASS — 14 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/core/app_exception.dart lib/data/seed.dart lib/features/category/data test/features/category/category_repository_impl_test.dart
git commit -m "feat(category): 添加分类仓储实现"
```

## 任务 12：待办数据访问层

**涉及文件：**
- 新建：`lib/features/todo/data/todo_dao.dart`
- 测试：`test/features/todo/todo_dao_test.dart`

**接口契约：**
- 消费：任务 7 的 `AppDatabase`、任务 10 的 `TodoMapper`
- 产出：`class TodoDao`，方法首参数均为 `DatabaseExecutor`：
  - `Future<List<TodoItem>> queryActive(DatabaseExecutor db, {String? categoryId, String? keyword})`
  - `Future<List<TodoItem>> queryCompleted(DatabaseExecutor db, {String? categoryId, String? keyword})`
  - `Future<List<TodoItem>> queryAllActive(DatabaseExecutor db)` — 无过滤
  - `Future<TodoItem?> findById(DatabaseExecutor db, String id)`
  - `Future<int> maxActivePosition(DatabaseExecutor db)`
  - `Future<List<String>> completedIds(DatabaseExecutor db)`
  - `Future<void> insertRow(DatabaseExecutor db, TodoItem item)`
  - `Future<int> updateRow(DatabaseExecutor db, TodoItem item)`
  - `Future<int> updatePosition(DatabaseExecutor db, {required String id, required int position, required DateTime at})`
  - `Future<int> softDeleteRow(DatabaseExecutor db, {required String id, required DateTime at})`
  - `Future<int> softDeleteCompleted(DatabaseExecutor db, {required DateTime at})`

**语义约定：**
- `keyword` 对 `title` 与 `note` 做大小写不敏感的包含匹配，且 `%`、`_`、`\` 按字面量处理
- 活跃列表排序 `position ASC, created_at ASC, id ASC`；完成列表排序 `completed_at DESC, id ASC`
- `updatePosition` 同时刷新 `updated_at`

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/todo/todo_dao_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/data/todo_mapper.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

TodoItem make({
  required String id,
  String title = '事项',
  String? note,
  TodoStatus status = TodoStatus.active,
  int position = 1024,
  String? categoryId,
  DateTime? completedAt,
  DateTime? deletedAt,
}) =>
    TodoItem(
      id: id,
      title: title,
      note: note,
      status: status,
      categoryId: categoryId,
      position: position,
      completedAt: completedAt,
      createdAt: DateTime(2026, 12, 23),
      updatedAt: DateTime(2026, 12, 23),
      deletedAt: deletedAt,
    );

void main() {
  setUpAll(() => sqfliteFfiInit());

  const dao = TodoDao();
  late Database db;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async => db.close());

  Future<void> insert(TodoItem item) => dao.insertRow(db, item);

  group('queryActive', () {
    test('只返回未删除的未完成事项，按 position 升序', () async {
      await insert(make(id: 'b', position: 2048));
      await insert(make(id: 'a', position: 1024));
      await insert(make(id: 'done', status: TodoStatus.done));
      await insert(make(id: 'gone', deletedAt: DateTime(2026, 12, 24)));

      final list = await dao.queryActive(db);
      expect(list.map((e) => e.id), ['a', 'b']);
    });

    test('按分类过滤', () async {
      await insert(make(id: 'a', categoryId: 'c1'));
      await insert(make(id: 'b', categoryId: 'c2'));
      await insert(make(id: 'c'));

      final list = await dao.queryActive(db, categoryId: 'c1');
      expect(list.map((e) => e.id), ['a']);
    });

    test('keyword 匹配标题且大小写不敏感', () async {
      await insert(make(id: 'a', title: 'Write Weekly Report'));
      await insert(make(id: 'b', title: '买牛奶'));

      final list = await dao.queryActive(db, keyword: 'weekly');
      expect(list.map((e) => e.id), ['a']);
    });

    test('keyword 匹配备注', () async {
      await insert(make(id: 'a', title: '周报', note: '周五前提交'));
      await insert(make(id: 'b', title: '周报', note: '下周一'));

      final list = await dao.queryActive(db, keyword: '周五');
      expect(list.map((e) => e.id), ['a']);
    });

    test('keyword 中的百分号按字面量匹配', () async {
      await insert(make(id: 'a', title: '进度 50%'));
      await insert(make(id: 'b', title: '进度 500'));

      final list = await dao.queryActive(db, keyword: '%');
      expect(list.map((e) => e.id), ['a']);
    });

    test('keyword 中的下划线按字面量匹配', () async {
      await insert(make(id: 'a', title: 'a_b'));
      await insert(make(id: 'b', title: 'axb'));

      final list = await dao.queryActive(db, keyword: '_');
      expect(list.map((e) => e.id), ['a']);
    });

    test('分类与 keyword 同时生效取交集', () async {
      await insert(make(id: 'a', title: '周报', categoryId: 'c1'));
      await insert(make(id: 'b', title: '周报', categoryId: 'c2'));
      await insert(make(id: 'c', title: '牛奶', categoryId: 'c1'));

      final list = await dao.queryActive(db, categoryId: 'c1', keyword: '周报');
      expect(list.map((e) => e.id), ['a']);
    });

    test('无匹配时返回空列表', () async {
      await insert(make(id: 'a'));
      expect(await dao.queryActive(db, keyword: 'zzz'), isEmpty);
    });
  });

  group('queryCompleted', () {
    test('只返回未删除的已完成事项，按完成时间降序', () async {
      await insert(make(
        id: 'older',
        status: TodoStatus.done,
        completedAt: DateTime(2026, 12, 20),
      ));
      await insert(make(
        id: 'newer',
        status: TodoStatus.done,
        completedAt: DateTime(2026, 12, 22),
      ));
      await insert(make(id: 'active'));
      await insert(make(
        id: 'gone',
        status: TodoStatus.done,
        completedAt: DateTime(2026, 12, 23),
        deletedAt: DateTime(2026, 12, 24),
      ));

      final list = await dao.queryCompleted(db);
      expect(list.map((e) => e.id), ['newer', 'older']);
    });
  });

  group('queryAllActive', () {
    test('返回全部未完成事项且不含过滤条件', () async {
      await insert(make(id: 'a', categoryId: 'c1', position: 2048));
      await insert(make(id: 'b', categoryId: 'c2', position: 1024));
      await insert(make(id: 'c', status: TodoStatus.done));

      final list = await dao.queryAllActive(db);
      expect(list.map((e) => e.id), ['b', 'a']);
    });
  });

  group('findById', () {
    test('存在时返回实体', () async {
      await insert(make(id: 'a', title: '周报'));
      expect((await dao.findById(db, 'a'))!.title, '周报');
    });

    test('不存在时返回 null', () async {
      expect(await dao.findById(db, 'missing'), isNull);
    });
  });

  group('maxActivePosition', () {
    test('空表返回 0', () async {
      expect(await dao.maxActivePosition(db), 0);
    });

    test('忽略已完成与已删除事项', () async {
      await insert(make(id: 'a', position: 1024));
      await insert(make(id: 'b', status: TodoStatus.done, position: 9999));
      await insert(make(
        id: 'c',
        position: 8888,
        deletedAt: DateTime(2026, 12, 24),
      ));

      expect(await dao.maxActivePosition(db), 1024);
    });
  });

  group('updatePosition', () {
    test('更新 position 并刷新 updated_at', () async {
      await insert(make(id: 'a', position: 1024));
      final at = DateTime(2026, 12, 25, 10);

      final affected = await dao.updatePosition(db, id: 'a', position: 512, at: at);

      expect(affected, 1);
      final row = (await db.query('todo_items', where: 'id = ?', whereArgs: ['a']))
          .single;
      expect(row['position'], 512);
      expect(row['updated_at'], at.millisecondsSinceEpoch);
    });
  });

  group('softDelete', () {
    test('softDeleteRow 写入 deleted_at', () async {
      await insert(make(id: 'a'));
      final at = DateTime(2026, 12, 25);

      expect(await dao.softDeleteRow(db, id: 'a', at: at), 1);

      final row = (await db.query('todo_items', where: 'id = ?', whereArgs: ['a']))
          .single;
      expect(row['deleted_at'], at.millisecondsSinceEpoch);
    });

    test('重复软删除返回 0', () async {
      await insert(make(id: 'a'));
      await dao.softDeleteRow(db, id: 'a', at: DateTime(2026, 12, 25));
      expect(
        await dao.softDeleteRow(db, id: 'a', at: DateTime(2026, 12, 26)),
        0,
      );
    });

    test('completedIds 只返回未删除的已完成事项', () async {
      await insert(make(id: 'a', status: TodoStatus.done));
      await insert(make(id: 'b', status: TodoStatus.done));
      await insert(make(id: 'c'));
      await insert(make(
        id: 'd',
        status: TodoStatus.done,
        deletedAt: DateTime(2026, 12, 24),
      ));

      final ids = await dao.completedIds(db);
      expect(ids.toSet(), {'a', 'b'});
    });

    test('softDeleteCompleted 只软删除已完成事项', () async {
      await insert(make(id: 'a', status: TodoStatus.done));
      await insert(make(id: 'b'));
      final at = DateTime(2026, 12, 25);

      expect(await dao.softDeleteCompleted(db, at: at), 1);
      expect(await dao.queryActive(db).then((l) => l.length), 1);
      expect(await dao.queryCompleted(db), isEmpty);
    });
  });

  group('updateRow', () {
    test('整行覆盖可空字段', () async {
      await insert(make(id: 'a', note: '旧备注', categoryId: 'c1'));
      final updated = (await dao.findById(db, 'a'))!
          .copyWith(note: null, categoryId: null, title: '新标题');

      expect(await dao.updateRow(db, updated), 1);

      final reloaded = (await dao.findById(db, 'a'))!;
      expect(reloaded.title, '新标题');
      expect(reloaded.note, isNull);
      expect(reloaded.categoryId, isNull);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/todo/todo_dao_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/todo/data/todo_dao.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/features/todo/data/todo_dao.dart`：

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/todo/data/todo_mapper.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 待办表数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class TodoDao {
  const TodoDao();

  static const String _activeBase =
      'deleted_at IS NULL AND status = 0';
  static const String _completedBase =
      'deleted_at IS NULL AND status = 1';

  Future<List<TodoItem>> queryActive(
    DatabaseExecutor db, {
    String? categoryId,
    String? keyword,
  }) =>
      _query(
        db,
        base: _activeBase,
        orderBy: 'position ASC, created_at ASC, id ASC',
        categoryId: categoryId,
        keyword: keyword,
      );

  Future<List<TodoItem>> queryCompleted(
    DatabaseExecutor db, {
    String? categoryId,
    String? keyword,
  }) =>
      _query(
        db,
        base: _completedBase,
        orderBy: 'completed_at DESC, id ASC',
        categoryId: categoryId,
        keyword: keyword,
      );

  /// 无过滤的活跃列表，供排序计算使用。
  Future<List<TodoItem>> queryAllActive(DatabaseExecutor db) =>
      queryActive(db);

  Future<TodoItem?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'todo_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : TodoMapper.fromRow(rows.first);
  }

  Future<int> maxActivePosition(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT MAX(position) AS m FROM todo_items WHERE $_activeBase',
    );
    return (rows.first['m'] as int?) ?? 0;
  }

  Future<List<String>> completedIds(DatabaseExecutor db) async {
    final rows = await db.query(
      'todo_items',
      columns: ['id'],
      where: _completedBase,
    );
    return rows.map((r) => r['id']! as String).toList(growable: false);
  }

  Future<void> insertRow(DatabaseExecutor db, TodoItem item) async {
    await db.insert('todo_items', TodoMapper.toRow(item));
  }

  Future<int> updateRow(DatabaseExecutor db, TodoItem item) {
    return db.update(
      'todo_items',
      TodoMapper.toRow(item),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<int> updatePosition(
    DatabaseExecutor db, {
    required String id,
    required int position,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {
        'position': position,
        'updated_at': at.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }

  Future<int> softDeleteCompleted(
    DatabaseExecutor db, {
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: _completedBase,
    );
  }

  Future<List<TodoItem>> _query(
    DatabaseExecutor db, {
    required String base,
    required String orderBy,
    String? categoryId,
    String? keyword,
  }) async {
    final conditions = <String>[base];
    final args = <Object?>[];

    if (categoryId != null) {
      conditions.add('category_id = ?');
      args.add(categoryId);
    }

    if (keyword != null && keyword.trim().isNotEmpty) {
      final pattern = '%${_escapeLike(keyword.trim().toLowerCase())}%';
      conditions.add(
        r"(LOWER(title) LIKE ? ESCAPE '\' OR LOWER(COALESCE(note, '')) LIKE ? ESCAPE '\')",
      );
      args.addAll([pattern, pattern]);
    }

    final rows = await db.query(
      'todo_items',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: orderBy,
    );
    return rows.map(TodoMapper.fromRow).toList(growable: false);
  }

  /// 转义 LIKE 的通配符，使其按字面量匹配。
  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/todo/todo_dao_test.dart
```

预期：PASS — 19 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/features/todo/data/todo_dao.dart test/features/todo/todo_dao_test.dart
git commit -m "feat(todo): 添加待办数据访问层"
```

## 任务 13：待办仓储实现

**涉及文件：**
- 新建：`lib/features/todo/data/todo_repository_impl.dart`
- 测试：`test/features/todo/todo_repository_impl_test.dart`

**接口契约：**
- 消费：任务 6 的 `TodoRepository`、任务 12 的 `TodoDao`、任务 8 的 `PositionHelper`、任务 9 的 `ChangeLogDao`、任务 4 的 `Clock` 与 `AppDate`、任务 3 的 `UuidV7`
- 产出：`class TodoRepositoryImpl implements TodoRepository`，构造参数 `{required Database db, required Clock clock, TodoDao dao = const TodoDao(), ChangeLogDao changeLogDao = const ChangeLogDao()}`

**语义约定：**
- `create` / `update` 的标题去空格后不能为空；空白备注归一化为 null；`dueDate` 归一化到本地零点
- `update` 只覆盖标题、备注、截止日期、分类，**不改动** status、position、completedAt、deletedAt
- `complete` 设置 `status = done` 与 `completedAt`；`reopen` 清除 `completedAt` 并保留原 `position`
- 所有写操作在单事务内追加 `change_log`
- 本任务的 `moveActive` 只实现「取中点」路径；间隔耗尽时的整体重排在任务 14 实现

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/todo/todo_repository_impl_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  late Database db;
  late TodoRepositoryImpl repo;
  late ChangeLogDao changeLogDao;
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    changeLogDao = const ChangeLogDao();
    repo = TodoRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<TodoItem> createOne({
    String title = '事项',
    String? note,
    DateTime? dueDate,
    String? categoryId,
  }) async {
    final result = await repo.create(
      title: title,
      note: note,
      dueDate: dueDate,
      categoryId: categoryId,
    );
    return result.valueOrNull!;
  }

  Object? errorOf<T>(Result<T> result) =>
      result.fold(onSuccess: (_) => null, onFailure: (e) => e);

  group('create', () {
    test('position 依次追加，初始时间为当前时间', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      expect(a.position, 1024);
      expect(b.position, 2048);
      expect(a.createdAt, now);
      expect(a.updatedAt, now);
      expect(a.status, TodoStatus.active);
      expect(a.completedAt, isNull);
    });

    test('标题去空格后为空时失败', () async {
      final result = await repo.create(title: '   ');
      expect(errorOf(result), isA<InvalidArgumentException>());
    });

    test('标题与备注去除首尾空格，空白备注转 null', () async {
      final item = await createOne(title: '  周报  ', note: '   ');
      expect(item.title, '周报');
      expect(item.note, isNull);
    });

    test('截止日期归一化到当日零点', () async {
      final item = await createOne(dueDate: DateTime(2026, 12, 25, 18, 45));
      expect(item.dueDate, DateTime(2026, 12, 25));
    });

    test('不传截止日期时为 null', () async {
      expect((await createOne()).dueDate, isNull);
    });

    test('写入一条 insert 变更日志', () async {
      final item = await createOne();
      final logs = await changeLogDao.listAll(db);
      expect(logs.length, 1);
      expect(logs.single.entity, ChangeEntity.todo);
      expect(logs.single.entityId, item.id);
      expect(logs.single.op, ChangeOp.insert);
    });
  });

  group('listActive / listCompleted', () {
    test('活跃列表按 position 升序', () async {
      await createOne(title: 'A');
      await createOne(title: 'B');
      await createOne(title: 'C');

      final list = (await repo.listActive()).valueOrNull!;
      expect(list.map((e) => e.title), ['A', 'B', 'C']);
    });

    test('完成列表按完成时间降序', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);

      final laterRepo = TodoRepositoryImpl(
        db: db,
        clock: FixedClock(now.add(const Duration(hours: 1))),
      );
      await laterRepo.complete(b.id);

      final list = (await laterRepo.listCompleted()).valueOrNull!;
      expect(list.map((e) => e.title), ['B', 'A']);
    });

    test('支持分类与关键字过滤', () async {
      await createOne(title: '周报', categoryId: 'c1');
      await createOne(title: '周报', categoryId: 'c2');
      await createOne(title: '牛奶', categoryId: 'c1');

      final list = (await repo.listActive(categoryId: 'c1', keyword: '周报'))
          .valueOrNull!;
      expect(list.length, 1);
      expect(list.single.categoryId, 'c1');
    });
  });

  group('getById', () {
    test('存在时返回实体', () async {
      final item = await createOne(title: '周报');
      expect((await repo.getById(item.id)).valueOrNull!.title, '周报');
    });

    test('不存在时返回 NotFoundException', () async {
      expect(errorOf(await repo.getById('missing')), isA<NotFoundException>());
    });
  });

  group('update', () {
    test('更新标题、备注、截止日期与分类', () async {
      final item = await createOne(title: '旧标题', note: '旧备注');
      final laterRepo = TodoRepositoryImpl(
        db: db,
        clock: FixedClock(now.add(const Duration(hours: 2))),
      );

      final updated = (await laterRepo.update(
        item.copyWith(
          title: '  新标题  ',
          note: '新备注',
          dueDate: DateTime(2026, 12, 31, 20),
          categoryId: 'c1',
        ),
      )).valueOrNull!;

      expect(updated.title, '新标题');
      expect(updated.note, '新备注');
      expect(updated.dueDate, DateTime(2026, 12, 31));
      expect(updated.categoryId, 'c1');
      expect(updated.updatedAt, now.add(const Duration(hours: 2)));
      expect(updated.createdAt, now);
    });

    test('不改动 status、position 与 completedAt', () async {
      final item = await createOne(title: 'A');
      await repo.complete(item.id);
      final completed = (await repo.getById(item.id)).valueOrNull!;

      final updated = (await repo.update(
        completed.copyWith(title: 'B', status: TodoStatus.active, position: 1),
      )).valueOrNull!;

      expect(updated.status, TodoStatus.done);
      expect(updated.position, completed.position);
      expect(updated.completedAt, completed.completedAt);
    });

    test('可清除备注、截止日期与分类', () async {
      final item = await createOne(
        title: 'A',
        note: '备注',
        dueDate: DateTime(2026, 12, 31),
        categoryId: 'c1',
      );

      final updated = (await repo.update(
        item.copyWith(note: null, dueDate: null, categoryId: null),
      )).valueOrNull!;

      expect(updated.note, isNull);
      expect(updated.dueDate, isNull);
      expect(updated.categoryId, isNull);
    });

    test('标题为空时失败', () async {
      final item = await createOne();
      expect(
        errorOf(await repo.update(item.copyWith(title: '  '))),
        isA<InvalidArgumentException>(),
      );
    });

    test('更新不存在的事项返回 NotFoundException', () async {
      final ghost = TodoItem(
        id: 'missing',
        title: 'x',
        status: TodoStatus.active,
        position: 1024,
        createdAt: now,
        updatedAt: now,
      );
      expect(errorOf(await repo.update(ghost)), isA<NotFoundException>());
    });

    test('写入一条 update 变更日志', () async {
      final item = await createOne();
      await repo.update(item.copyWith(title: 'B'));
      final logs = await changeLogDao.listAll(db);
      expect(logs.last.op, ChangeOp.update);
      expect(logs.last.entityId, item.id);
    });
  });

  group('complete', () {
    test('设置完成状态与完成时间，并移出活跃列表', () async {
      final item = await createOne(title: 'A');

      final completed = (await repo.complete(item.id)).valueOrNull!;

      expect(completed.status, TodoStatus.done);
      expect(completed.completedAt, now);
      expect(completed.updatedAt, now);
      expect((await repo.listActive()).valueOrNull, isEmpty);
      expect((await repo.listCompleted()).valueOrNull!.length, 1);
    });

    test('不存在时返回 NotFoundException', () async {
      expect(errorOf(await repo.complete('missing')), isA<NotFoundException>());
    });
  });

  group('reopen', () {
    test('撤销完成后回到活跃列表并保留原 position', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);

      final reopened = (await repo.reopen(a.id)).valueOrNull!;

      expect(reopened.status, TodoStatus.active);
      expect(reopened.completedAt, isNull);
      expect(reopened.position, a.position);
      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
      expect(b.position, 2048);
    });

    test('已删除事项不能撤销完成', () async {
      final item = await createOne();
      await repo.complete(item.id);
      await repo.softDelete(item.id);

      expect(errorOf(await repo.reopen(item.id)), isA<NotFoundException>());
    });
  });

  group('softDelete', () {
    test('软删除后两个列表都不再包含该事项', () async {
      final item = await createOne();

      expect((await repo.softDelete(item.id)).isSuccess, isTrue);
      expect((await repo.listActive()).valueOrNull, isEmpty);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
    });

    test('数据库中记录仍在且 deleted_at 非空', () async {
      final item = await createOne();
      await repo.softDelete(item.id);

      final row =
          (await db.query('todo_items', where: 'id = ?', whereArgs: [item.id]))
              .single;
      expect(row['deleted_at'], now.millisecondsSinceEpoch);
    });

    test('不存在时返回 NotFoundException', () async {
      expect(errorOf(await repo.softDelete('missing')), isA<NotFoundException>());
    });

    test('写入一条 delete 变更日志', () async {
      final item = await createOne();
      await repo.softDelete(item.id);

      final logs = await changeLogDao.listAll(db);
      expect(logs.last.op, ChangeOp.delete);
      expect(logs.last.entityId, item.id);
    });
  });

  group('clearCompleted', () {
    test('只软删除已完成事项', () async {
      final a = await createOne(title: 'A');
      await createOne(title: 'B');
      await repo.complete(a.id);

      expect((await repo.clearCompleted()).isSuccess, isTrue);
      expect((await repo.listCompleted()).valueOrNull, isEmpty);
      expect((await repo.listActive()).valueOrNull!.map((e) => e.title), ['B']);
    });

    test('为每条被删除事项写入 delete 日志', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      await repo.complete(a.id);
      await repo.complete(b.id);

      await repo.clearCompleted();

      final logs = await changeLogDao.listAll(db);
      final deletes = logs.where((e) => e.op == ChangeOp.delete).toList();
      expect(deletes.map((e) => e.entityId).toSet(), {a.id, b.id});
    });

    test('没有已完成事项时不做任何事', () async {
      await createOne();
      final before = (await changeLogDao.listAll(db)).length;

      expect((await repo.clearCompleted()).isSuccess, isTrue);
      expect((await changeLogDao.listAll(db)).length, before);
    });
  });

  group('moveActive（取中点路径）', () {
    test('移到列表顶部时取后一项 position 的一半', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      expect((await repo.moveActive(id: b.id, newIndex: 0)).isSuccess, isTrue);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['B', 'A']);
      expect(active.first.position, 512);
      expect(a.position, 1024);
    });

    test('移到列表底部时取前一项 position 加 gap', () async {
      await createOne(title: 'A');
      final b = await createOne(title: 'B');

      await repo.moveActive(id: b.id, newIndex: 1);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect(active.last.position, 2048);
    });

    test('移到两项之间时取中点', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      final c = await createOne(title: 'C');

      await repo.moveActive(id: c.id, newIndex: 1);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'C', 'B']);
      expect(active[1].position, 1536);
      expect(a.position, 1024);
      expect(b.position, 2048);
    });

    test('移动到原位置不改变顺序', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');

      await repo.moveActive(id: a.id, newIndex: 0);

      final active = (await repo.listActive()).valueOrNull!;
      expect(active.map((e) => e.title), ['A', 'B']);
      expect(b.position, 2048);
    });

    test('newIndex 越界时返回 InvalidArgumentException', () async {
      final a = await createOne(title: 'A');
      await createOne(title: 'B');

      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: 2)),
        isA<InvalidArgumentException>(),
      );
      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: -1)),
        isA<InvalidArgumentException>(),
      );
    });

    test('事项不存在或已完成时返回 NotFoundException', () async {
      final a = await createOne(title: 'A');
      await repo.complete(a.id);

      expect(
        errorOf(await repo.moveActive(id: a.id, newIndex: 0)),
        isA<NotFoundException>(),
      );
      expect(
        errorOf(await repo.moveActive(id: 'missing', newIndex: 0)),
        isA<NotFoundException>(),
      );
    });

    test('写入一条 update 变更日志', () async {
      final a = await createOne(title: 'A');
      final b = await createOne(title: 'B');
      final before = (await changeLogDao.listAll(db)).length;

      await repo.moveActive(id: b.id, newIndex: 0);

      final logs = await changeLogDao.listAll(db);
      expect(logs.length, before + 1);
      expect(logs.last.op, ChangeOp.update);
      expect(logs.last.entityId, b.id);
    });
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/todo/todo_repository_impl_test.dart
```

预期：FAIL — `Target of URI doesn't exist: 'package:wtnotes/features/todo/data/todo_repository_impl.dart'`。

- [ ] **步骤 3：编写最小实现**

创建 `lib/features/todo/data/todo_repository_impl.dart`：

```dart
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/core/uuid_v7.dart';
import 'package:wtnotes/data/position_helper.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

class TodoRepositoryImpl implements TodoRepository {
  TodoRepositoryImpl({
    required Database db,
    required Clock clock,
    TodoDao dao = const TodoDao(),
    ChangeLogDao changeLogDao = const ChangeLogDao(),
  })  : _db = db,
        _clock = clock,
        _dao = dao,
        _changeLogDao = changeLogDao;

  final Database _db;
  final Clock _clock;
  final TodoDao _dao;
  final ChangeLogDao _changeLogDao;

  @override
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  }) =>
      _guard(() => _dao.queryActive(
            _db,
            categoryId: categoryId,
            keyword: keyword,
          ));

  @override
  Future<Result<List<TodoItem>>> listCompleted({
    String? categoryId,
    String? keyword,
  }) =>
      _guard(() => _dao.queryCompleted(
            _db,
            categoryId: categoryId,
            keyword: keyword,
          ));

  @override
  Future<Result<TodoItem>> getById(String id) => _guard(() async {
        final item = await _dao.findById(_db, id);
        if (item == null || item.isDeleted) {
          throw NotFoundException('事项不存在: $id');
        }
        return item;
      });

  @override
  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
  }) =>
      _guard(() async {
        final trimmed = title.trim();
        if (trimmed.isEmpty) {
          throw const InvalidArgumentException('事项标题不能为空');
        }
        final now = _clock.now();
        return _db.transaction((txn) async {
          final item = TodoItem(
            id: UuidV7.generate(now: now),
            title: trimmed,
            note: _normalizeNote(note),
            status: TodoStatus.active,
            dueDate: _normalizeDueDate(dueDate),
            categoryId: categoryId,
            position: PositionHelper.append(await _dao.maxActivePosition(txn)),
            createdAt: now,
            updatedAt: now,
          );
          await _dao.insertRow(txn, item);
          await _log(txn, item.id, ChangeOp.insert, now);
          return item;
        });
      });

  @override
  Future<Result<TodoItem>> update(TodoItem item) => _guard(() async {
        final trimmed = item.title.trim();
        if (trimmed.isEmpty) {
          throw const InvalidArgumentException('事项标题不能为空');
        }
        final now = _clock.now();
        return _db.transaction((txn) async {
          final existing = await _require(txn, item.id);
          final updated = existing.copyWith(
            title: trimmed,
            note: _normalizeNote(item.note),
            dueDate: _normalizeDueDate(item.dueDate),
            categoryId: item.categoryId,
            updatedAt: now,
          );
          await _dao.updateRow(txn, updated);
          await _log(txn, updated.id, ChangeOp.update, now);
          return updated;
        });
      });

  @override
  Future<Result<TodoItem>> complete(String id) => _guard(() async {
        final now = _clock.now();
        return _db.transaction((txn) async {
          final existing = await _require(txn, id);
          final updated = existing.copyWith(
            status: TodoStatus.done,
            completedAt: now,
            updatedAt: now,
          );
          await _dao.updateRow(txn, updated);
          await _log(txn, id, ChangeOp.update, now);
          return updated;
        });
      });

  @override
  Future<Result<TodoItem>> reopen(String id) => _guard(() async {
        final now = _clock.now();
        return _db.transaction((txn) async {
          final existing = await _require(txn, id);
          final updated = existing.copyWith(
            status: TodoStatus.active,
            completedAt: null,
            updatedAt: now,
          );
          await _dao.updateRow(txn, updated);
          await _log(txn, id, ChangeOp.update, now);
          return updated;
        });
      });

  @override
  Future<Result<void>> softDelete(String id) => _guard(() async {
        final now = _clock.now();
        await _db.transaction((txn) async {
          await _require(txn, id);
          await _dao.softDeleteRow(txn, id: id, at: now);
          await _log(txn, id, ChangeOp.delete, now);
        });
      });

  @override
  Future<Result<void>> clearCompleted() => _guard(() async {
        final now = _clock.now();
        await _db.transaction((txn) async {
          final ids = await _dao.completedIds(txn);
          if (ids.isEmpty) return;
          await _dao.softDeleteCompleted(txn, at: now);
          for (final id in ids) {
            await _log(txn, id, ChangeOp.delete, now);
          }
        });
      });

  @override
  Future<Result<void>> moveActive({
    required String id,
    required int newIndex,
  }) =>
      _guard(() async {
        final now = _clock.now();
        await _db.transaction((txn) async {
          final all = await _dao.queryAllActive(txn);
          final currentIndex = all.indexWhere((e) => e.id == id);
          if (currentIndex < 0) {
            throw NotFoundException('事项不存在或已完成: $id');
          }

          if (newIndex < 0 || newIndex > all.length - 1) {
            throw InvalidArgumentException('newIndex 越界: $newIndex');
          }

          final reordered = List<TodoItem>.from(all)
            ..removeAt(currentIndex)
            ..insert(newIndex, all[currentIndex]);

          final before = newIndex > 0 ? reordered[newIndex - 1].position : null;
          final after = newIndex < reordered.length - 1
              ? reordered[newIndex + 1].position
              : null;
          final position = PositionHelper.between(before, after);

          if (position == null) {
            throw UnimplementedError('间隔耗尽时的整体重排将在下一任务实现');
          }

          await _dao.updatePosition(txn, id: id, position: position, at: now);
          await _log(txn, id, ChangeOp.update, now);
        });
      });

  Future<TodoItem> _require(DatabaseExecutor txn, String id) async {
    final existing = await _dao.findById(txn, id);
    if (existing == null || existing.isDeleted) {
      throw NotFoundException('事项不存在: $id');
    }
    return existing;
  }

  Future<void> _log(
    DatabaseExecutor txn,
    String id,
    ChangeOp op,
    DateTime at,
  ) =>
      _changeLogDao.append(
        txn,
        entity: ChangeEntity.todo,
        entityId: id,
        op: op,
        updatedAt: at,
      );

  static String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static DateTime? _normalizeDueDate(DateTime? dueDate) =>
      dueDate == null ? null : AppDate.startOfDay(dueDate);

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/todo/todo_repository_impl_test.dart
```

预期：PASS — 30 个测试通过。

- [ ] **步骤 5：提交**

```bash
git add lib/features/todo/data/todo_repository_impl.dart test/features/todo/todo_repository_impl_test.dart
git commit -m "feat(todo): 添加待办仓储实现"
```

## 任务 14：间隔耗尽时的整体重排

**涉及文件：**
- 修改：`lib/features/todo/data/todo_repository_impl.dart`（替换 `moveActive` 中的 `UnimplementedError` 分支）
- 测试：`test/features/todo/todo_repository_rebalance_test.dart`

**接口契约：**
- 消费：任务 13 已实现的 `TodoRepositoryImpl`、任务 8 的 `PositionHelper.rebalanced`
- 产出：`moveActive` 在邻居间隔不足时按目标顺序整体重排，间隔恢复为 `gap`；仅为 `position` 实际发生变化的项追加 `change_log`

**语义约定：** 重排保持 `moveActive` 指定的目标顺序，重排后相邻项间隔重新回到 `PositionHelper.gap`。

- [ ] **步骤 1：编写会失败的测试**

创建 `test/features/todo/todo_repository_rebalance_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  const dao = TodoDao();
  const changeLogDao = ChangeLogDao();
  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);

  late Database db;
  late TodoRepositoryImpl repo;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = TodoRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  /// 直接写库以构造相邻 position 的密集数据，模拟间隔被消耗殆尽。
  Future<void> seed(String id, int position) => dao.insertRow(
        db,
        TodoItem(
          id: id,
          title: id,
          status: TodoStatus.active,
          position: position,
          createdAt: now,
          updatedAt: now,
        ),
      );

  test('间隔耗尽时整体重排并保持目标顺序', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 1026);
    await seed('d', 2048);

    final result = await repo.moveActive(id: 'd', newIndex: 1);

    expect(result.isSuccess, isTrue);
    final active = (await repo.listActive()).valueOrNull!;
    expect(active.map((e) => e.id), ['a', 'd', 'b', 'c']);
    expect(active.map((e) => e.position), [1024, 2048, 3072, 4096]);
  });

  test('重排只为 position 发生变化的项写日志', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 1026);
    await seed('d', 2048);
    final before = (await changeLogDao.listAll(db)).length;

    await repo.moveActive(id: 'd', newIndex: 1);

    final logs = (await changeLogDao.listAll(db)).sublist(before);
    expect(logs.map((e) => e.entityId).toSet(), {'b', 'c'});
    expect(logs.every((e) => e.op == ChangeOp.update), isTrue);
    expect(logs.every((e) => e.entity == ChangeEntity.todo), isTrue);
  });

  test('重排后新增事项仍追加到末尾', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('c', 2048);
    await repo.moveActive(id: 'c', newIndex: 1);

    final created = (await repo.create(title: '新事项')).valueOrNull!;

    expect(created.position, 4096);
    final active = (await repo.listActive()).valueOrNull!;
    expect(active.map((e) => e.id), ['a', 'c', 'b', created.id]);
  });

  test('重排不改动已完成与已删除事项', () async {
    await seed('a', 1024);
    await seed('b', 1025);
    await seed('done', 2048);
    final completed = (await repo.complete('done')).valueOrNull!;
    await seed('c', 3072);

    await repo.moveActive(id: 'c', newIndex: 1);

    final reloaded = (await repo.getById('done')).valueOrNull!;
    expect(reloaded.position, completed.position);
    expect(reloaded.status, TodoStatus.done);
  });
}
```

- [ ] **步骤 2：运行测试，确认失败**

```bash
flutter test test/features/todo/todo_repository_rebalance_test.dart
```

预期：FAIL — 第一个测试抛出 `UnimplementedError: 间隔耗尽时的整体重排将在下一任务实现`。

- [ ] **步骤 3：编写最小实现**

在 `lib/features/todo/data/todo_repository_impl.dart` 的 `moveActive` 中，把：

```dart
          final position = PositionHelper.between(before, after);

          if (position == null) {
            throw UnimplementedError('间隔耗尽时的整体重排将在下一任务实现');
          }

          await _dao.updatePosition(txn, id: id, position: position, at: now);
          await _log(txn, id, ChangeOp.update, now);
```

替换为：

```dart
          final position = PositionHelper.between(before, after);

          if (position != null) {
            await _dao.updatePosition(txn, id: id, position: position, at: now);
            await _log(txn, id, ChangeOp.update, now);
            return;
          }

          final positions = PositionHelper.rebalanced(reordered.length);
          for (var i = 0; i < reordered.length; i++) {
            final current = reordered[i];
            if (current.position == positions[i]) continue;
            await _dao.updatePosition(
              txn,
              id: current.id,
              position: positions[i],
              at: now,
            );
            await _log(txn, current.id, ChangeOp.update, now);
          }
```

- [ ] **步骤 4：运行测试，确认通过**

```bash
flutter test test/features/todo/todo_repository_rebalance_test.dart
flutter test test/features/todo/todo_repository_impl_test.dart
```

预期：两个文件均 PASS — 新增 4 个重排测试通过，且任务 13 的 30 个测试无回归。

- [ ] **步骤 5：提交**

```bash
git add lib/features/todo/data/todo_repository_impl.dart test/features/todo/todo_repository_rebalance_test.dart
git commit -m "feat(todo): 间隔耗尽时整体重排"
```

## 任务 15：数据层端到端流程测试

**涉及文件：**
- 测试：`test/integration/data_layer_flow_test.dart`

**接口契约：**
- 消费：任务 11 的 `CategoryRepositoryImpl`、任务 13/14 的 `TodoRepositoryImpl`、任务 9 的 `ChangeLogDao`
- 产出：无新生产代码，本任务锁定跨仓储协作与事务原子性的回归防线

- [ ] **步骤 1：编写测试**

创建 `test/integration/data_layer_flow_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/category/data/category_repository_impl.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_log_entry.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 追加日志时必定抛错，用于验证事务原子性。
class _FailingChangeLogDao implements ChangeLogDao {
  const _FailingChangeLogDao();

  @override
  Future<void> append(
    DatabaseExecutor db, {
    required ChangeEntity entity,
    required String entityId,
    required ChangeOp op,
    required DateTime updatedAt,
  }) async {
    throw StateError('日志写入失败');
  }

  @override
  Future<List<ChangeLogEntry>> listAll(Database db) async => const [];

  @override
  Future<int> maxSeq(Database db) async => 0;
}

void main() {
  setUpAll(() => sqfliteFfiInit());

  final now = DateTime(2026, 12, 23, 9, 30);
  final clock = FixedClock(now);
  const changeLogDao = ChangeLogDao();

  late Database db;
  late TodoRepositoryImpl todoRepo;
  late CategoryRepositoryImpl categoryRepo;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    todoRepo = TodoRepositoryImpl(db: db, clock: clock);
    categoryRepo = CategoryRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<TodoItem> create(String title, {String? categoryId, String? note}) async {
    final result = await todoRepo.create(
      title: title,
      note: note,
      categoryId: categoryId,
      dueDate: DateTime(2026, 12, 25),
    );
    return result.valueOrNull!;
  }

  test('完整的待办生命周期', () async {
    await categoryRepo.seedDefaults();
    final categories = (await categoryRepo.list()).valueOrNull!;
    expect(categories.length, 3);
    final work = categories.first;

    final a = await create('写周报', categoryId: work.id);
    final b = await create('买牛奶');
    final c = await create('读书', note: '第三章');

    await todoRepo.moveActive(id: c.id, newIndex: 0);
    await todoRepo.complete(a.id);

    expect(
      (await todoRepo.listActive()).valueOrNull!.map((e) => e.title),
      ['读书', '买牛奶'],
    );
    expect(
      (await todoRepo.listCompleted()).valueOrNull!.map((e) => e.title),
      ['写周报'],
    );

    await todoRepo.reopen(a.id);
    expect(
      (await todoRepo.listActive()).valueOrNull!.map((e) => e.title),
      ['读书', '写周报', '买牛奶'],
    );

    await todoRepo.softDelete(b.id);
    expect(
      (await todoRepo.listActive()).valueOrNull!.map((e) => e.title),
      ['读书', '写周报'],
    );

    await todoRepo.complete(a.id);
    expect((await todoRepo.clearCompleted()).isSuccess, isTrue);
    expect((await todoRepo.listCompleted()).valueOrNull, isEmpty);
    expect(
      (await todoRepo.listActive()).valueOrNull!.map((e) => e.title),
      ['读书'],
    );

    final logs = await changeLogDao.listAll(db);
    final seqs = logs.map((e) => e.seq).toList();
    expect(seqs, orderedEquals(seqs.toList()..sort()));
    expect(seqs.toSet().length, seqs.length);
    expect(
      logs.map((e) => e.op).toSet(),
      containsAll([ChangeOp.insert, ChangeOp.update, ChangeOp.delete]),
    );
    expect(
      logs.map((e) => e.entity).toSet(),
      containsAll([ChangeEntity.todo, ChangeEntity.category]),
    );
    expect(await changeLogDao.maxSeq(db), seqs.last);
  });

  test('分类软删除不影响关联事项', () async {
    await categoryRepo.seedDefaults();
    final work = (await categoryRepo.list()).valueOrNull!.first;
    final item = await create('写周报', categoryId: work.id);

    await categoryRepo.softDelete(work.id);

    final reloaded = (await todoRepo.getById(item.id)).valueOrNull!;
    expect(reloaded.categoryId, work.id);
    expect((await categoryRepo.list()).valueOrNull!.length, 2);
  });

  test('变更日志写入失败时业务数据一并回滚', () async {
    final failing = TodoRepositoryImpl(
      db: db,
      clock: clock,
      changeLogDao: const _FailingChangeLogDao(),
    );

    final result = await failing.create(title: '写周报');

    expect(result.isSuccess, isFalse);
    expect(await db.query('todo_items'), isEmpty);
  });

  test('所有写操作均在事务中完成，失败不留脏数据', () async {
    final item = await create('写周报');
    final before = await db.query('todo_items');

    final failing = TodoRepositoryImpl(
      db: db,
      clock: clock,
      changeLogDao: const _FailingChangeLogDao(),
    );
    await failing.complete(item.id);
    await failing.softDelete(item.id);

    expect(await db.query('todo_items'), before);
    final reloaded = (await todoRepo.getById(item.id)).valueOrNull!;
    expect(reloaded.isCompleted, isFalse);
    expect(reloaded.isDeleted, isFalse);
  });
}
```

- [ ] **步骤 2：运行测试，确认通过**

```bash
flutter test test/integration/data_layer_flow_test.dart
```

预期：PASS — 4 个测试通过。

- [ ] **步骤 3：提交**

```bash
git add test/integration/data_layer_flow_test.dart
git commit -m "test: 添加数据层端到端流程测试"
```

## 任务 16：阶段收尾验证

**涉及文件：**
- 修改：`docs/plans/env-notes.md`

**接口契约：**
- 消费：任务 0–15 的全部产出
- 产出：静态分析零问题、全部测试通过、阶段 1A 完成标记

- [ ] **步骤 1：全量静态分析**

```bash
flutter analyze
```

预期：`No issues found!`。若有 info/warning，逐条修复后重跑。

- [ ] **步骤 2：全量测试**

```bash
flutter test
```

预期：全部通过，测试总数约 130 个（core 23 + data 18 + sync 5 + category 16 + todo 66 + integration 4）。

- [ ] **步骤 3：核对领域层未引入平台依赖**

```bash
grep -rn "sqflite\|package:flutter/\|flutter_riverpod" lib/features/todo/domain lib/features/category/domain
```

预期：无输出。若有输出，说明领域层违反分层约束，需移除该 import。

- [ ] **步骤 4：核对无物理删除**

```bash
grep -rn "delete(" lib/features lib/data
```

预期：无输出。所有删除必须走 `softDeleteRow` / `softDeleteCompleted`。

- [ ] **步骤 5：更新环境记录**

在 `docs/plans/env-notes.md` 末尾追加：

```markdown
## 阶段 1A 完成状态

- 数据层与领域层完成，`flutter analyze` 零问题，`flutter test` 全部通过
- 领域层无 sqflite / flutter 依赖，无物理删除
- 尚未接入 UI，入口 `lib/main.dart` 仍为占位
```

- [ ] **步骤 6：提交**

```bash
git add -A
git commit -m "chore: 完成阶段 1A 领域层与数据层"
```

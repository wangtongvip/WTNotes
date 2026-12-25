# 环境记录

## Flutter

- 版本：Flutter 3.50.4（channel stable，revision fd84ba6db8，2026-12-18）
- Dart：3.14.4
- 安装路径：`~/development/flutter`
- 启用方式：`export PATH="$HOME/development/flutter/bin:$PATH"`

## flutter doctor 摘要（2026-12-23）

| 项 | 状态 | 说明 |
|---|---|---|
| Flutter | ✓ | 3.50.4，macOS 27.2.1 darwin-arm64 |
| Android toolchain | ! | 缺 `cmdline-tools` 组件，license 状态未知 |
| Xcode | ! | Xcode 27.2，未安装 iOS 27.2 Simulator runtime |
| Chrome | ✓ | |
| Connected device | ✓ | 检测到 `T_iPhoneXs Max`（需解锁并开启开发者模式） |

## 阶段 4 打包前需修复

- Android：安装 Android SDK cmdline-tools，然后执行 `flutter doctor --android-licenses` 接受许可
- iOS：在 Xcode > Settings > Components 安装 iOS 27.2 Simulator runtime

## 备注

- 本项目为本地项目，不使用 git 提交（计划中的 commit 步骤全部跳过）

## 阶段 1A 完成状态

- 数据层与领域层完成，`flutter analyze` 零问题，`flutter test` 143 个测试全部通过
- 领域层无 sqflite / flutter 依赖，无物理删除（删除一律走 `softDeleteRow` / `softDeleteCompleted`）
- 尚未接入 UI，入口 `lib/main.dart` 仍为占位
- 仓储实现的注入依赖已改为公开 `final` 字段 + 初始化形式参数（`db` / `clock` / `dao` / `changeLogDao`），以满足 `prefer_initializing_formals`
- Flutter 3.50 模板使用 `package:material_ui/material_ui.dart` 而非 `package:flutter/material.dart`，阶段 1B 的 UI 代码需注意

## Android 构建验证（2026-12-24）

- `flutter build apk --debug` 通过，产物 `build/app/outputs/flutter-apk/app-debug.apk`（约 169 MB）
- **不需要** cmdline-tools：`flutter doctor` 仍报缺该组件，但 Gradle 会自动补齐 platform / build-tools 并接受 license
- `android/app/build.gradle.kts` 的 `compileSdk = 37`：androidx.core 1.19 要求编译到 API 37，高于 Flutter 3.50 默认的 36
- `sqflite_common_ffi` 已移入 `dev_dependencies`：它的 sqlite3 native assets hook 会让 Android 生产构建去 GitHub 下载预编译产物（`lib/` 零引用，仅 `test/` 使用）
- 静态核对通过：权限 RECEIVE_BOOT_COMPLETED / SCHEDULE_EXACT_ALARM / VIBRATE / POST_NOTIFICATIONS；receiver `ScheduledNotificationReceiver` 与 `ScheduledNotificationBootReceiver`（含 4 个开机 action）；`res/drawable/ic_notification.xml` 入包；13 个 dex（multidex 生效）；`j$/time` 脱糖引用存在；`application-label` 为 WTNotes
- 未验证：真机 / 模拟器运行（会占用窗口与 CPU，需用户同意后再做）

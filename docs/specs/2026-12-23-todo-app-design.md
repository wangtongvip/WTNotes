# 跨平台待办事项 App 设计文档

日期：2026-12-23
状态：已确认

## 1. 目标与范围

做一个在 macOS、Windows、HarmonyOS、Android、iOS 上都能使用的待办事项 App。

**首期交付**

1. 新增事项、显示事项列表、拖动排列优先级、设置完成状态和备注；完成的事项进入完成列表。
2. 针对所有事项的待办列表检查提醒：默认每天 09:30 和 14:30 各提醒一次，使用系统通知；设置里可增加、编辑、删除提醒时间。
3. 桌面小组件实时显示待办任务列表。
4. 各平台可安装的安装包。

**首期不做（YAGNI）**

- 登录、账号体系、数据同步的**功能实现**（只做结构预留，见第 7 节）
- 单条事项的定时提醒
- 子任务、重复任务、附件
- Windows 桌面小组件（放二期）
- 小组件内交互式勾选（iOS 17+ / macOS 14+ 支持，放二期）

**经确认的增强项**

- 截止日期与逾期标记，截止日期默认"无"
- 分类标签
- 搜索与筛选
- 导出 / 导入备份

## 2. 技术选型

**结论：Flutter**，一套 Dart 代码覆盖五端。

| 方案 | 五端覆盖 | 鸿蒙 | 桌面成熟度 | 小组件 | 成本 |
|---|---|---|---|---|---|
| **Flutter** | 一套代码 | OpenHarmony SIG 官方 fork | 官方 stable | 需写原生 | 中 |
| React Native | 桌面靠 rn-windows / rn-macos 拼 | react-native-harmony | 一般 | 需原生 | 中高 |
| Kotlin Multiplatform + Compose | 无鸿蒙支持 | 无 | 好 | 需原生 | 中高 |
| Tauri v2 + Capacitor | 无鸿蒙支持 | 无 | 强 | 需原生 | 中 |
| 全原生 | 五套代码 | 有 | 有 | 原生最顺 | 极高 |

**关键依赖**

| 关注点 | 选择 | 理由 |
|---|---|---|
| 状态管理 | Riverpod | 编译期安全、不依赖 BuildContext，样板代码少于 Bloc |
| 数据库 | sqflite | Drift 依赖 `sqlite3_flutter_libs`、Isar 是自研存储，二者在鸿蒙端均无官方适配；sqflite 是唯一五端都有适配的选择。代价是失去编译期类型安全，用手写 DAO 层补回 |
| 通知 | flutter_local_notifications | Android / iOS / macOS / Windows 官方支持；鸿蒙端自写桥接 |
| 拖拽 | 内置 `ReorderableListView` | 移动端触摸与桌面端鼠标均支持 |
| 鸿蒙 SDK | `openharmony-sig/flutter_flutter`（3.22.0-ohos） | Flutter 官方上游未提供鸿蒙支持 |

**已知风险与应对**

- 鸿蒙端插件覆盖不全 → 平台能力一律走接口隔离，鸿蒙端单独实现，缺口可控。
- 官方 Flutter 与 SIG fork 可能无法共存 → 搭建时验证；无法共存则统一使用 SIG fork。
- 鸿蒙数据库适配需实测 → 数据层通过 DAO 接口访问，若 sqflite 的 ohos 版本不可用则替换为 SIG 适配的 SQLite 插件，业务层不受影响。

## 3. 架构

严格单向依赖：

```
presentation  (Flutter UI + Riverpod)
     ↓
domain        (实体、用例、Repository 接口)      ← 不依赖任何平台或数据库
     ↓
data          (sqflite 实现、DAO、Mapper)
     ↓
platform      (通知调度 / 小组件桥接 / 共享存储)   ← 平台差异全部收敛在这里
```

**目录结构**

```
lib/
  app/              入口、路由、主题
  core/             时间、UUID、Result、平台能力接口定义
  features/
    todo/           domain / data / presentation
    category/       domain / data / presentation
    reminder/       domain / data / presentation
    settings/       presentation
  platform/
    notifications/  NotifierService 接口 + 各端实现
    widget_bridge/  WidgetBridge 接口 + 各端实现
```

原生代码：

```
ios/RunnerWidget/                              WidgetKit (SwiftUI)
macos/RunnerWidget/                            WidgetKit (SwiftUI)
android/app/src/main/.../TodoWidgetProvider.kt AppWidget
ohos/entry/src/main/ets/widget/                ArkTS 服务卡片
```

## 4. 数据模型

所有实体统一带 `id`（UUID v7，时间有序）、`created_at`、`updated_at`、`deleted_at`（软删除）。

```
todo_items
  id           TEXT PRIMARY KEY
  title        TEXT NOT NULL
  note         TEXT NULL
  status       INTEGER NOT NULL     -- 0 = 待办, 1 = 已完成
  due_date     INTEGER NULL         -- 本地日期，NULL 表示"无"
  category_id  TEXT NULL
  position     INTEGER NOT NULL     -- 待办列表排序位置
  completed_at INTEGER NULL
  created_at   INTEGER NOT NULL
  updated_at   INTEGER NOT NULL
  deleted_at   INTEGER NULL

categories
  id, name, color, position, created_at, updated_at, deleted_at

reminder_schedules
  id, time_of_day (HH:mm), enabled, created_at, updated_at, deleted_at

change_log
  entity_type, entity_id, op, updated_at
```

**排序规则**

- 待办列表按 `position` 升序；完成列表按 `completed_at` 降序。
- `position` 采用稀疏步长，初始间隔 1024。拖动后取前后两项中点；当相邻间隔小于 1 时触发一次整体重排，避免频繁重写全表。
- 排序更新在单个事务内完成。

## 5. 功能设计

### 5.1 导航

响应式布局，桌面与移动端共用同一套状态：

- 桌面端（macOS / Windows）：左侧导航栏 + 右侧内容区
- 移动端（iOS / Android / 鸿蒙）：底部 TabBar
- 三个主区：待办 / 完成 / 设置

### 5.2 待办页

- 顶部搜索框（标题 + 备注实时过滤）+ 分类筛选 chips（全部 / 各分类）；搜索与分类同时生效，取交集
- 列表支持拖拽排序：移动端长按拖动，桌面端鼠标直接拖；筛选或搜索激活时禁用拖拽（避免对不可见的子集排序产生歧义）
- 快速新增：输入标题回车即创建；展开可填备注、截止日期、分类
- 勾选完成：条目动画移出列表，底部提示「已移入完成列表 · 撤销」，3 秒内可反悔
- 逾期标记：截止日期早于今天显示红色，今天到期显示橙色；未设置截止日期时不显示

### 5.3 完成页

- 按完成时间倒序展示
- 同样支持搜索与分类筛选
- 支持「撤销完成」，事项回到待办列表原 `position`
- 支持「清空已完成」（软删除）

### 5.4 设置页

- 提醒时间管理：列出全部时间，支持新增 / 编辑 / 删除 / 单独开关，另有全局总开关
- 分类管理：增删改，预设「工作 / 生活 / 学习」
- 数据备份：导出 JSON；导入时按 id 合并，`updated_at` 较新的覆盖
- 关于：版本号

### 5.5 提醒机制

- 每天在设置的时间点触发一次，通知内容动态生成：「你有 N 条待办」+ 前 3 条标题
- 实现方式：数据每次变更后重排近期所有待触发的提醒（今天与次日）。提醒数量少（每天 2～5 次），远低于 iOS 64 条待发通知上限，因此内容可以准确而不必提前写死
- 权限：首次启动引导授权；被拒绝时设置页显示提示并提供跳转系统设置的入口

### 5.6 小组件

- 内容：待办前 N 条（小号 3 / 中号 5 / 大号 8），带分类色点与逾期标记
- 点击条目通过 deep link 跳转到 App 对应页面
- 数据通道：统一 JSON 快照格式 `widget_snapshot`，只含前 N 条待办所需字段。Flutter 侧是唯一写入方，各端原生小组件只读不写

**刷新机制（各平台能力不对等，属平台限制）**

| 平台 | 刷新方式 | 实际表现 |
|---|---|---|
| Android | 主动更新广播 | 准实时 |
| 鸿蒙 | `formManager.updateForm` + 定时刷新 | 准实时 |
| iOS / macOS | App 活跃时主动 `reloadAllTimelines`；App 未运行时由系统按预算调度 | App 在前台时几乎即时；App 关闭后由系统控制，通常 15 分钟到数小时不等 |

### 5.7 各端原生实现

| 平台 | 通知 | 小组件 | 数据通道 |
|---|---|---|---|
| iOS | flutter_local_notifications | WidgetKit (SwiftUI) | App Group 共享文件 |
| macOS | flutter_local_notifications | WidgetKit (SwiftUI) | App Group（开启 App Sandbox 权限） |
| Android | flutter_local_notifications | AppWidget (Kotlin + RemoteViews) | 应用内部存储共享文件 |
| 鸿蒙 | 自写桥接 | ArkTS 服务卡片 | 应用内共享文件 |
| Windows | flutter_local_notifications | 二期 | — |

## 6. 错误处理

- 用 `Result<T>` 统一封装失败，UI 层转换为提示
- 数据库带 `schemaVersion` 与迁移脚本，升级不丢数据
- Android 12+ 拿不到精确闹钟权限时降级为近似提醒，不静默失效
- 小组件快照写入失败时静默降级，不影响主流程
- 导入备份先校验格式与版本号，校验失败则完全不改动现有数据

## 7. 同步与账号的预留

当前不实现任何网络代码与账号 UI，只保证结构上可接入。

- UI 与用例只依赖 Repository 接口，不直接访问数据库；未来加同步只需新增远端数据源与同步引擎，UI 层无需改动
- 所有实体带 UUID v7 主键、`updated_at`，删除一律软删除（否则无法把"已删除"传播到其他终端）
- `change_log` 表记录实体变更，未来增量同步以它作为游标
- `AuthService` 接口当前返回本地匿名身份（设备 ID），未来替换为账号体系
- 冲突策略定为按 `updated_at` 后写入者胜（LWW）

## 8. 测试策略

- **单元测试**：稀疏 position 排序、提醒时间计算与重排、`change_log` 写入、备份合并、逾期判断
- **Widget 测试**：列表渲染、空状态、搜索过滤、逾期标记
- **集成测试**（真实 SQLite）：增删改查、拖动重排、软删除、导出再导入
- **手动验收**：原生部分无法自动化，产出逐平台验收清单，覆盖通知触发、小组件刷新、拖拽、deep link 跳转

## 9. 构建与交付

| 平台 | 产物 | 本机可行性 |
|---|---|---|
| macOS | `.dmg`（Developer ID 签名 + 公证） | 可行，使用 Apple 开发者账号 |
| iOS | `.ipa`（ad-hoc 或 TestFlight） | 可行，使用 Apple 开发者账号 |
| Android | `.apk`（自签名 release） | 可行 |
| 鸿蒙 | `.hap`（开发者证书签名） | 可行，本机已有 DevEco Studio |
| Windows | `.exe` / `.msix` | **不可行**，macOS 无法交叉编译 |

Windows 交付提供一键构建脚本与 GitHub Actions workflow（含 Windows runner）。实际出包需将代码推送到 GitHub 执行 CI，或使用 Windows 虚拟机，该决策不阻塞开发。

## 10. 实施阶段

工作量大且可独立验证，按阶段推进，每个阶段结束后都可运行、可验收：

| 阶段 | 内容 | 产出 |
|---|---|---|
| 1 | 工程搭建、Flutter SDK 与鸿蒙 fork 就位、数据层（含迁移与 `change_log`）、待办与完成列表、拖拽排序、备注、截止日期、分类、搜索筛选 | 可在 macOS 运行的 App |
| 2 | 提醒调度（全部五端通知）、设置页（提醒时间、分类管理、备份导入导出） | 提醒可用 |
| 3 | 小组件：共享快照通道 + Android / iOS / macOS / 鸿蒙 四个原生小组件 | 小组件可用 |
| 4 | 逐端构建打包、签名、安装验证、手动验收清单 | 五端安装包 |

## 11. 环境现状

已具备：Xcode 27.2、Android SDK、Java 17、CocoaPods、DevEco Studio、Node 23、Homebrew、Python 3.13。

缺失：Flutter SDK、鸿蒙版 Flutter fork。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqflite.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/backup/data/backup_service.dart';
import 'package:wtnotes/features/category/application/category_deletion_service.dart';
import 'package:wtnotes/features/category/data/category_repository_impl.dart';
import 'package:wtnotes/features/category/domain/category_deletion.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_repository_impl.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_repository.dart';
import 'package:wtnotes/features/reminder/data/reminder_repository_impl.dart';
import 'package:wtnotes/features/reminder/domain/reminder_repository.dart';
import 'package:wtnotes/features/settings/data/app_settings_repository_impl.dart';
import 'package:wtnotes/features/settings/domain/app_settings_repository.dart';
import 'package:wtnotes/features/todo/data/todo_repository_impl.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';

/// 仓储装配。数据层实现只在这里出现一次，presentation 层只依赖接口。
///
/// 放在 data 层是为了让各 feature 的 presentation 之间不必互相引用。

/// 数据库连接。应用生命周期内只打开一次，ProviderScope 销毁时关闭。
final databaseProvider = FutureProvider<Database>((ref) async {
  final path = p.join(
    await databaseFactory.getDatabasesPath(),
    AppDatabase.defaultFileName,
  );
  final db = await AppDatabase.open(path: path);
  ref.onDispose(() => db.close());
  return db;
});

final todoRepositoryProvider = FutureProvider<TodoRepository>((ref) async {
  final db = await ref.watch(databaseProvider.future);
  return TodoRepositoryImpl(db: db, clock: const SystemClock());
});

final categoryRepositoryProvider = FutureProvider<CategoryRepository>((
  ref,
) async {
  final db = await ref.watch(databaseProvider.future);
  final repo = CategoryRepositoryImpl(db: db, clock: const SystemClock());
  await repo.seedDefaults();
  return repo;
});

final reminderRepositoryProvider = FutureProvider<ReminderRepository>((
  ref,
) async {
  final db = await ref.watch(databaseProvider.future);
  final repo = ReminderRepositoryImpl(db: db, clock: const SystemClock());
  await repo.seedDefaults();
  return repo;
});

final itemReminderRepositoryProvider = FutureProvider<ItemReminderRepository>((
  ref,
) async {
  final db = await ref.watch(databaseProvider.future);
  return ItemReminderRepositoryImpl(db: db, clock: const SystemClock());
});

final appSettingsRepositoryProvider = FutureProvider<AppSettingsRepository>((
  ref,
) async {
  final db = await ref.watch(databaseProvider.future);
  return AppSettingsRepositoryImpl(db: db);
});

final backupServiceProvider = FutureProvider<BackupService>((ref) async {
  final db = await ref.watch(databaseProvider.future);
  return BackupService(db: db, clock: const SystemClock());
});

/// 删除分类时的占用清单与原子改派。跨分类与事项两个实体，由服务独占事务。
final categoryDeletionProvider = FutureProvider<CategoryDeletion>((ref) async {
  final db = await ref.watch(databaseProvider.future);
  return CategoryDeletionService(db: db, clock: const SystemClock());
});

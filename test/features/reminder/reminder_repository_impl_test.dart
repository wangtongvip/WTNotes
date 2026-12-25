import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/reminder/data/reminder_repository_impl.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late ReminderRepositoryImpl repo;
  final clock = FixedClock(DateTime(2026, 12, 23, 9, 0));

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = ReminderRepositoryImpl(db: db, clock: clock);
  });

  tearDown(() async => db.close());

  Future<List<ReminderSchedule>> list() async {
    final result = await repo.list();
    return result.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
  }

  test('seedDefaults 写入 09:30 与 14:30', () async {
    await repo.seedDefaults();
    final items = await list();
    expect(items.map((e) => e.label), ['09:30', '14:30']);
    expect(items.every((e) => e.enabled), isTrue);
  });

  test('seedDefaults 在已有记录时不做任何事', () async {
    await repo.seedDefaults();
    await repo.create(hour: 20, minute: 15);
    await repo.seedDefaults();
    expect((await list()).length, 3);
  });

  test('create 拒绝重复时刻', () async {
    await repo.seedDefaults();
    final result = await repo.create(hour: 9, minute: 30);
    expect(result.isSuccess, isFalse);
    expect(
      result.fold(onSuccess: (_) => null, onFailure: (e) => e),
      isA<InvalidArgumentException>(),
    );
  });

  test('create 拒绝越界时刻', () async {
    expect((await repo.create(hour: 24, minute: 0)).isSuccess, isFalse);
    expect((await repo.create(hour: 9, minute: 60)).isSuccess, isFalse);
  });

  test('update 允许改到未占用的时刻，并拒绝撞车', () async {
    await repo.seedDefaults();
    final original = (await list()).first;

    final moved = await repo.update(original.copyWith(hour: 8, minute: 0));
    expect(moved.isSuccess, isTrue);
    expect((await list()).first.label, '08:00');

    final clash = await repo.update(original.copyWith(hour: 14, minute: 30));
    expect(clash.isSuccess, isFalse);
  });

  test('update 覆盖 updatedAt 并允许保持自身时刻', () async {
    await repo.seedDefaults();
    final original = (await list()).first;

    final toggled = await repo.update(
      original.copyWith(enabled: false, updatedAt: DateTime(2000)),
    );
    final value = toggled.fold(onSuccess: (v) => v, onFailure: (e) => throw e);
    expect(value.enabled, isFalse);
    expect(value.updatedAt, clock.fixed);
  });

  test('softDelete 后不再出现在列表，再次删除报不存在', () async {
    await repo.seedDefaults();
    final id = (await list()).first.id;

    expect((await repo.softDelete(id)).isSuccess, isTrue);
    expect((await list()).length, 1);

    final again = await repo.softDelete(id);
    expect(
      again.fold(onSuccess: (_) => null, onFailure: (e) => e),
      isA<NotFoundException>(),
    );
  });

  test('写入同时追加 change_log', () async {
    await repo.seedDefaults();
    final rows = await db.query(
      'change_log',
      where: 'entity_type = ?',
      whereArgs: ['reminder'],
    );
    expect(rows.length, 2);
    expect(rows.map((r) => r['op']), ['insert', 'insert']);
  });

  test('update 未知 id 返回 NotFoundException', () async {
    final result = await repo.update(
      ReminderSchedule(
        id: 'missing',
        hour: 9,
        minute: 0,
        enabled: true,
        createdAt: clock.fixed,
        updatedAt: clock.fixed,
      ),
    );
    expect(
      result.fold(onSuccess: (_) => null, onFailure: (e) => e),
      isA<NotFoundException>(),
    );
  });
}

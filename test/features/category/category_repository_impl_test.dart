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

  Future<Category> createOne({
    String name = '工作',
    int color = 0xFF4A90D9,
  }) async {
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
      expect(
        result.fold(onSuccess: (_) => null, onFailure: (e) => e),
        isA<InvalidArgumentException>(),
      );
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

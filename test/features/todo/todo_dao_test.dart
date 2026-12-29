import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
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
  int? completedPosition,
  DateTime? deletedAt,
}) => TodoItem(
  id: id,
  title: title,
  note: note,
  status: status,
  categoryId: categoryId,
  position: position,
  completedAt: completedAt,
  completedPosition: completedPosition,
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
      await insert(
        make(
          id: 'older',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 20),
        ),
      );
      await insert(
        make(
          id: 'newer',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 22),
        ),
      );
      await insert(make(id: 'active'));
      await insert(
        make(
          id: 'gone',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 23),
          deletedAt: DateTime(2026, 12, 24),
        ),
      );

      final list = await dao.queryCompleted(db);
      expect(list.map((e) => e.id), ['newer', 'older']);
    });

    test('有 completed_position 时按降序展示，旧数据 null 排在最后', () async {
      await insert(
        make(
          id: 'low',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 22),
          completedPosition: 1024,
        ),
      );
      await insert(
        make(
          id: 'high',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 20),
          completedPosition: 3072,
        ),
      );
      await insert(
        make(
          id: 'legacy',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 24),
        ),
      );
      await insert(
        make(
          id: 'mid',
          status: TodoStatus.done,
          completedAt: DateTime(2026, 12, 21),
          completedPosition: 2048,
        ),
      );

      final list = await dao.queryCompleted(db);
      expect(list.map((e) => e.id), ['high', 'mid', 'low', 'legacy']);
    });
  });

  group('queryAllCompleted', () {
    test('返回全部已完成事项，不含活跃与已删除事项', () async {
      await insert(
        make(
          id: 'b',
          status: TodoStatus.done,
          completedPosition: 1024,
          categoryId: 'c1',
        ),
      );
      await insert(
        make(
          id: 'a',
          status: TodoStatus.done,
          completedPosition: 2048,
          categoryId: 'c2',
        ),
      );
      await insert(make(id: 'active'));
      await insert(
        make(
          id: 'gone',
          status: TodoStatus.done,
          deletedAt: DateTime(2026, 12, 24),
        ),
      );

      final list = await dao.queryAllCompleted(db);
      expect(list.map((e) => e.id), ['a', 'b']);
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
      await insert(
        make(id: 'c', position: 8888, deletedAt: DateTime(2026, 12, 24)),
      );

      expect(await dao.maxActivePosition(db), 1024);
    });
  });

  group('maxCompletedPosition', () {
    test('空表返回 0', () async {
      expect(await dao.maxCompletedPosition(db), 0);
    });

    test('忽略活跃、已删除与未排序的已完成事项', () async {
      await insert(
        make(id: 'done', status: TodoStatus.done, completedPosition: 2048),
      );
      await insert(
        make(id: 'legacy', status: TodoStatus.done, completedPosition: null),
      );
      await insert(make(id: 'active', position: 9999));
      await insert(
        make(
          id: 'gone',
          status: TodoStatus.done,
          completedPosition: 8888,
          deletedAt: DateTime(2026, 12, 24),
        ),
      );

      expect(await dao.maxCompletedPosition(db), 2048);
    });
  });

  group('updateCompletedPosition', () {
    test('更新 completed_position 并刷新 updated_at', () async {
      await insert(
        make(id: 'a', status: TodoStatus.done, completedPosition: 1024),
      );
      final at = DateTime(2026, 12, 25, 10);

      final affected = await dao.updateCompletedPosition(
        db,
        id: 'a',
        position: 4096,
        at: at,
      );

      expect(affected, 1);
      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: ['a'],
      )).single;
      expect(row['completed_position'], 4096);
      expect(row['position'], 1024);
      expect(row['updated_at'], at.millisecondsSinceEpoch);
    });
  });

  group('updatePosition', () {
    test('更新 position 并刷新 updated_at', () async {
      await insert(make(id: 'a', position: 1024));
      final at = DateTime(2026, 12, 25, 10);

      final affected = await dao.updatePosition(
        db,
        id: 'a',
        position: 512,
        at: at,
      );

      expect(affected, 1);
      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: ['a'],
      )).single;
      expect(row['position'], 512);
      expect(row['updated_at'], at.millisecondsSinceEpoch);
    });
  });

  group('softDelete', () {
    test('softDeleteRow 写入 deleted_at', () async {
      await insert(make(id: 'a'));
      final at = DateTime(2026, 12, 25);

      expect(await dao.softDeleteRow(db, id: 'a', at: at), 1);

      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: ['a'],
      )).single;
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
      await insert(
        make(
          id: 'd',
          status: TodoStatus.done,
          deletedAt: DateTime(2026, 12, 24),
        ),
      );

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
      final updated = (await dao.findById(
        db,
        'a',
      ))!.copyWith(note: null, categoryId: null, title: '新标题');

      expect(await dao.updateRow(db, updated), 1);

      final reloaded = (await dao.findById(db, 'a'))!;
      expect(reloaded.title, '新标题');
      expect(reloaded.note, isNull);
      expect(reloaded.categoryId, isNull);
    });
  });

  group('回收站', () {
    test('queryDeleted 只返回已删除事项，按删除时间倒序', () async {
      await insert(make(id: 'a', deletedAt: DateTime(2026, 12, 24)));
      await insert(make(id: 'b', deletedAt: DateTime(2026, 12, 25)));
      await insert(make(id: 'c'));
      await insert(
        make(
          id: 'd',
          status: TodoStatus.done,
          deletedAt: DateTime(2026, 12, 23),
        ),
      );

      final list = await dao.queryDeleted(db);
      expect(list.map((e) => e.id), ['b', 'a', 'd']);
    });

    test('queryDeleted 支持分类与关键字过滤', () async {
      await insert(
        make(
          id: 'a',
          title: '周报',
          categoryId: 'c1',
          deletedAt: DateTime(2026, 12, 24),
        ),
      );
      await insert(
        make(
          id: 'b',
          title: '牛奶',
          categoryId: 'c1',
          deletedAt: DateTime(2026, 12, 24),
        ),
      );
      await insert(
        make(
          id: 'c',
          title: '周报',
          categoryId: 'c2',
          deletedAt: DateTime(2026, 12, 24),
        ),
      );

      expect((await dao.queryDeleted(db, categoryId: 'c1')).map((e) => e.id), [
        'a',
        'b',
      ]);
      expect((await dao.queryDeleted(db, keyword: '周报')).map((e) => e.id), [
        'a',
        'c',
      ]);
    });

    test('deletedIds 只返回已删除事项的 id', () async {
      await insert(make(id: 'a', deletedAt: DateTime(2026, 12, 24)));
      await insert(make(id: 'b'));

      expect((await dao.deletedIds(db)).toSet(), {'a'});
    });

    test('restoreRow 清空 deleted_at 并刷新 updated_at', () async {
      await insert(make(id: 'a', deletedAt: DateTime(2026, 12, 24)));
      final at = DateTime(2026, 12, 25, 10);

      expect(await dao.restoreRow(db, id: 'a', at: at), 1);

      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: ['a'],
      )).single;
      expect(row['deleted_at'], isNull);
      expect(row['updated_at'], at.millisecondsSinceEpoch);
    });

    test('restoreRow 对活跃事项返回 0', () async {
      await insert(make(id: 'a'));

      expect(await dao.restoreRow(db, id: 'a', at: DateTime(2026, 12, 25)), 0);
      expect((await dao.findById(db, 'a'))!.isDeleted, isFalse);
    });

    test('purgeRow 物理删除回收站事项，不动活跃事项', () async {
      await insert(make(id: 'gone', deletedAt: DateTime(2026, 12, 24)));
      await insert(make(id: 'alive'));

      expect(await dao.purgeRow(db, 'gone'), 1);
      expect(await dao.findById(db, 'gone'), isNull);
      expect(await dao.findById(db, 'alive'), isNotNull);
    });

    test('purgeRow 对活跃事项返回 0', () async {
      await insert(make(id: 'alive'));

      expect(await dao.purgeRow(db, 'alive'), 0);
      expect(await dao.findById(db, 'alive'), isNotNull);
    });

    test('purgeAllDeleted 清空回收站，活跃与已完成事项不受影响', () async {
      await insert(make(id: 'gone1', deletedAt: DateTime(2026, 12, 24)));
      await insert(
        make(
          id: 'gone2',
          status: TodoStatus.done,
          deletedAt: DateTime(2026, 12, 24),
        ),
      );
      await insert(make(id: 'alive'));
      await insert(make(id: 'done', status: TodoStatus.done));

      expect(await dao.purgeAllDeleted(db), 2);
      expect((await dao.queryAll(db)).map((e) => e.id).toSet(), {
        'alive',
        'done',
      });
    });
  });

  group('分类占用', () {
    test('queryByCategory 含未完成、已完成与已删除事项', () async {
      await insert(make(id: 'a', categoryId: 'c1'));
      await insert(make(id: 'b', categoryId: 'c1', status: TodoStatus.done));
      await insert(
        make(id: 'c', categoryId: 'c1', deletedAt: DateTime(2026, 12, 24)),
      );
      await insert(make(id: 'd', categoryId: 'c2'));
      await insert(make(id: 'e'));

      final list = await dao.queryByCategory(db, 'c1');
      expect(list.map((e) => e.id).toSet(), {'a', 'b', 'c'});
    });

    test('queryByCategory 无占用时返回空列表', () async {
      await insert(make(id: 'a', categoryId: 'c2'));

      expect(await dao.queryByCategory(db, 'c1'), isEmpty);
    });

    test('reassignCategory 改派分类并刷新 updated_at', () async {
      await insert(make(id: 'a', categoryId: 'c1'));
      final at = DateTime(2026, 12, 25, 10);

      expect(
        await dao.reassignCategory(db, id: 'a', categoryId: 'c2', at: at),
        1,
      );

      final row = (await db.query(
        'todo_items',
        where: 'id = ?',
        whereArgs: ['a'],
      )).single;
      expect(row['category_id'], 'c2');
      expect(row['updated_at'], at.millisecondsSinceEpoch);
    });

    test('reassignCategory 传 null 表示改为无分类', () async {
      await insert(make(id: 'a', categoryId: 'c1'));

      expect(
        await dao.reassignCategory(
          db,
          id: 'a',
          categoryId: null,
          at: DateTime(2026, 12, 25),
        ),
        1,
      );
      expect((await dao.findById(db, 'a'))!.categoryId, isNull);
    });
  });
}

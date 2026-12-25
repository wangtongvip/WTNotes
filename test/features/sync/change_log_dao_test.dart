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

  group('ChangeEntity.fromWire', () {
    test('解析全部已知实体', () {
      expect(ChangeEntity.fromWire('todo'), ChangeEntity.todo);
      expect(ChangeEntity.fromWire('category'), ChangeEntity.category);
      expect(ChangeEntity.fromWire('reminder'), ChangeEntity.reminder);
      expect(ChangeEntity.fromWire('itemReminder'), ChangeEntity.itemReminder);
    });

    test('未知实体抛出 StateError', () {
      expect(() => ChangeEntity.fromWire('unknown'), throwsStateError);
    });
  });
}

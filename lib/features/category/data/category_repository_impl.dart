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
    required this.db,
    required this.clock,
    this.dao = const CategoryDao(),
    this.changeLogDao = const ChangeLogDao(),
  });

  final Database db;
  final Clock clock;
  final CategoryDao dao;
  final ChangeLogDao changeLogDao;

  @override
  Future<Result<List<Category>>> list() =>
      _guard(() async => dao.queryActive(db));

  @override
  Future<Result<Category>> create({required String name, required int color}) =>
      _guard(() async {
        final trimmed = name.trim();
        if (trimmed.isEmpty) {
          throw const InvalidArgumentException('分类名称不能为空');
        }
        final now = clock.now();
        return db.transaction((txn) async {
          final category = Category(
            id: UuidV7.generate(now: now),
            name: trimmed,
            color: color,
            position: PositionHelper.append(await dao.maxPosition(txn)),
            createdAt: now,
            updatedAt: now,
          );
          await dao.insertRow(txn, category);
          await changeLogDao.append(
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
    final now = clock.now();
    return db.transaction((txn) async {
      final existing = await dao.findById(txn, category.id);
      if (existing == null || existing.isDeleted) {
        throw NotFoundException('分类不存在: ${category.id}');
      }
      final updated = category.copyWith(updatedAt: now);
      await dao.updateRow(txn, updated);
      await changeLogDao.append(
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
    final now = clock.now();
    await db.transaction((txn) async {
      final existing = await dao.findById(txn, id);
      if (existing == null || existing.isDeleted) {
        throw NotFoundException('分类不存在: $id');
      }
      await dao.softDeleteRow(txn, id: id, at: now);
      await changeLogDao.append(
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
    final now = clock.now();
    await db.transaction((txn) async {
      if (await dao.countActive(txn) > 0) return;
      final base = await dao.maxPosition(txn);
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
        await dao.insertRow(txn, category);
        await changeLogDao.append(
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

import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/position_helper.dart';
import 'package:wtnotes/data/seed.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

/// 内存版待办仓储，语义与 [TodoRepositoryImpl] 对齐，供 widget 测试使用。
class FakeTodoRepository implements TodoRepository {
  FakeTodoRepository({DateTime? now})
    : _now = now ?? DateTime(2026, 12, 23, 9, 30);

  final DateTime _now;
  final List<TodoItem> _items = [];
  int _counter = 0;

  List<TodoItem> get _active =>
      _items
          .where((e) => !e.isDeleted && e.status == TodoStatus.active)
          .toList()
        ..sort((a, b) => a.position.compareTo(b.position));

  List<TodoItem> get _completed =>
      _items.where((e) => !e.isDeleted && e.status == TodoStatus.done).toList()
        ..sort((a, b) {
          final ap = a.completedPosition;
          final bp = b.completedPosition;
          if (ap != null && bp == null) return -1;
          if (ap == null && bp != null) return 1;
          if (ap != null && bp != null) {
            final byPosition = bp.compareTo(ap);
            if (byPosition != 0) return byPosition;
          }
          final byTime = (b.completedAt ?? _now).compareTo(
            a.completedAt ?? _now,
          );
          return byTime != 0 ? byTime : a.id.compareTo(b.id);
        });

  List<TodoItem> get _deleted =>
      _items.where((e) => e.isDeleted).toList()..sort((a, b) {
        final byTime = (b.deletedAt ?? _now).compareTo(a.deletedAt ?? _now);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });

  /// 全部事项（含回收站），仅供测试替身与断言使用。
  List<TodoItem> get items => List.unmodifiable(_items);

  /// 改派分类，仅供测试替身使用。
  void reassign(String id, String? categoryId) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(
      categoryId: categoryId,
      updatedAt: _now,
    );
  }

  static bool _match(TodoItem item, String? categoryId, String? keyword) {
    if (categoryId != null && item.categoryId != categoryId) return false;
    if (keyword != null &&
        !item.title.toLowerCase().contains(keyword.toLowerCase())) {
      return false;
    }
    return true;
  }

  TodoItem _require(String id) {
    for (final item in _items) {
      if (item.id == id && !item.isDeleted) return item;
    }
    throw NotFoundException('事项不存在: $id');
  }

  TodoItem _requireDeleted(String id) {
    for (final item in _items) {
      if (item.id == id && item.isDeleted) return item;
    }
    throw NotFoundException('回收站中没有该事项: $id');
  }

  void _replace(TodoItem updated) {
    final index = _items.indexWhere((e) => e.id == updated.id);
    _items[index] = updated;
  }

  @override
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  }) async =>
      Success(_active.where((e) => _match(e, categoryId, keyword)).toList());

  @override
  Future<Result<List<TodoItem>>> listCompleted({
    String? categoryId,
    String? keyword,
  }) async =>
      Success(_completed.where((e) => _match(e, categoryId, keyword)).toList());

  @override
  Future<Result<TodoItem>> getById(String id) async {
    try {
      return Success(_require(id));
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      return const Failure(InvalidArgumentException('事项标题不能为空'));
    }
    _counter++;
    final maxPosition = _active.isEmpty ? 0 : _active.last.position;
    final item = TodoItem(
      id: 'fake-$_counter',
      title: trimmed,
      note: note?.trim().isEmpty ?? true ? null : note!.trim(),
      status: TodoStatus.active,
      dueDate: dueDate == null
          ? null
          : DateTime(dueDate.year, dueDate.month, dueDate.day),
      categoryId: categoryId,
      position: PositionHelper.append(maxPosition),
      createdAt: _now,
      updatedAt: _now,
    );
    _items.add(item);
    return Success(item);
  }

  @override
  Future<Result<TodoItem>> update(TodoItem item) async {
    try {
      final existing = _require(item.id);
      final updated = existing.copyWith(
        title: item.title.trim(),
        note: item.note,
        dueDate: item.dueDate,
        categoryId: item.categoryId,
        updatedAt: _now,
      );
      _replace(updated);
      return Success(updated);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<TodoItem>> complete(String id) async {
    try {
      final existing = _require(id);
      final maxPosition = _completed
          .map((e) => e.completedPosition)
          .whereType<int>()
          .fold(0, (max, value) => value > max ? value : max);
      final updated = existing.copyWith(
        status: TodoStatus.done,
        completedAt: _now,
        completedPosition: PositionHelper.append(maxPosition),
        updatedAt: _now,
      );
      _replace(updated);
      return Success(updated);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<TodoItem>> reopen(String id) async {
    try {
      final existing = _require(id);
      final updated = existing.copyWith(
        status: TodoStatus.active,
        completedAt: null,
        completedPosition: null,
        updatedAt: _now,
      );
      _replace(updated);
      return Success(updated);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    try {
      final existing = _require(id);
      _replace(existing.copyWith(deletedAt: _now, updatedAt: _now));
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<void>> clearCompleted() async {
    for (final item in _completed) {
      _replace(item.copyWith(deletedAt: _now, updatedAt: _now));
    }
    return const Success(null);
  }

  @override
  Future<Result<List<TodoItem>>> listDeleted({
    String? categoryId,
    String? keyword,
  }) async =>
      Success(_deleted.where((e) => _match(e, categoryId, keyword)).toList());

  @override
  Future<Result<TodoItem>> restore(String id) async {
    try {
      final existing = _requireDeleted(id);
      final restored = existing.copyWith(deletedAt: null, updatedAt: _now);
      _replace(restored);
      return Success(restored);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<void>> purge(String id) async {
    try {
      _requireDeleted(id);
      _items.removeWhere((e) => e.id == id);
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<void>> purgeAll() async {
    _items.removeWhere((e) => e.isDeleted);
    return const Success(null);
  }

  @override
  Future<Result<void>> moveActive({
    required String id,
    required int newIndex,
  }) async {
    try {
      final all = _active;
      final currentIndex = all.indexWhere((e) => e.id == id);
      if (currentIndex < 0) {
        return Failure(NotFoundException('事项不存在或已完成: $id'));
      }
      if (newIndex < 0 || newIndex > all.length - 1) {
        return Failure(InvalidArgumentException('newIndex 越界: $newIndex'));
      }
      final reordered = List<TodoItem>.from(all)
        ..removeAt(currentIndex)
        ..insert(newIndex, all[currentIndex]);
      final positions = PositionHelper.rebalanced(reordered.length);
      for (var i = 0; i < reordered.length; i++) {
        _replace(reordered[i].copyWith(position: positions[i]));
      }
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<Result<void>> moveCompleted({
    required String id,
    required int newIndex,
  }) async {
    try {
      final all = _completed;
      final currentIndex = all.indexWhere((e) => e.id == id);
      if (currentIndex < 0) {
        return Failure(NotFoundException('事项不存在或未完成: $id'));
      }
      if (newIndex < 0 || newIndex > all.length - 1) {
        return Failure(InvalidArgumentException('newIndex 越界: $newIndex'));
      }
      final reordered = List<TodoItem>.from(all)
        ..removeAt(currentIndex)
        ..insert(newIndex, all[currentIndex]);
      final positions = PositionHelper.rebalanced(reordered.length).reversed
          .toList(growable: false);
      for (var i = 0; i < reordered.length; i++) {
        _replace(reordered[i].copyWith(completedPosition: positions[i]));
      }
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }
}

/// 内存版分类仓储。
class FakeCategoryRepository implements CategoryRepository {
  final List<Category> _categories = [];
  int _counter = 0;

  /// 全部分类（含已删除），仅供测试替身与断言使用。
  List<Category> get all => List.unmodifiable(_categories);

  @override
  Future<Result<List<Category>>> list() async => Success(
    _categories.where((c) => !c.isDeleted).toList()
      ..sort((a, b) => a.position.compareTo(b.position)),
  );

  @override
  Future<Result<Category>> create({
    required String name,
    required int color,
  }) async {
    _counter++;
    final now = DateTime(2026, 12, 23, 9, 30);
    final category = Category(
      id: 'cat-$_counter',
      name: name.trim(),
      color: color,
      position: PositionHelper.append(_categories.length * PositionHelper.gap),
      createdAt: now,
      updatedAt: now,
    );
    _categories.add(category);
    return Success(category);
  }

  @override
  Future<Result<Category>> update(Category category) async {
    final index = _categories.indexWhere((c) => c.id == category.id);
    if (index < 0) {
      return Failure(NotFoundException('分类不存在: ${category.id}'));
    }
    _categories[index] = category;
    return Success(category);
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    final index = _categories.indexWhere((c) => c.id == id);
    if (index < 0) {
      return Failure(NotFoundException('分类不存在: $id'));
    }
    _categories[index] = _categories[index].copyWith(
      deletedAt: DateTime(2026, 12, 23, 9, 30),
    );
    return const Success(null);
  }

  @override
  Future<Result<void>> seedDefaults() async {
    if (_categories.any((c) => !c.isDeleted)) return const Success(null);
    final now = DateTime(2026, 12, 23, 9, 30);
    for (var i = 0; i < DefaultCategories.values.length; i++) {
      _counter++;
      final preset = DefaultCategories.values[i];
      _categories.add(
        Category(
          id: 'cat-$_counter',
          name: preset.name,
          color: preset.color,
          position: (i + 1) * PositionHelper.gap,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    return const Success(null);
  }
}

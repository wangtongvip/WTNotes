import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/widget/application/widget_publisher.dart';

import '../../support/fake_repositories.dart';
import '../../support/fake_widget_bridge.dart';

class _FailingTodoRepository implements TodoRepository {
  @override
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  }) async => Failure(StateError('db down'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingTodoRepository implements TodoRepository {
  @override
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  }) async => throw StateError('boom');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final now = DateTime(2026, 12, 24, 9);

  test('成功发布：写入快照并返回条数', () async {
    final todos = FakeTodoRepository(now: now);
    final categories = FakeCategoryRepository();
    final seed = await categories.seedDefaults();
    expect(seed.isSuccess, isTrue);
    final cat = (await categories.list()).valueOrNull!.first;
    await todos.create(
      title: '提交周报',
      dueDate: DateTime(2026, 12, 23),
      categoryId: cat.id,
    );
    await todos.create(title: '买菜');
    final bridge = FakeWidgetBridge();

    final publisher = WidgetPublisher(
      todos: todos,
      categories: categories,
      bridge: bridge,
      clock: FixedClock(now),
    );
    final result = await publisher.publish();

    expect(result, isA<Success<int>>());
    expect((result as Success<int>).value, 2);
    expect(bridge.published, hasLength(1));
    final json = jsonDecode(bridge.published.single) as Map<String, dynamic>;
    expect(json['version'], 1);
    expect(json['totalPending'], 2);
    expect(json['overdueCount'], 1);
    final items = json['items'] as List;
    expect((items.first as Map)['title'], '提交周报');
    expect((items.first as Map)['categoryName'], cat.name);
    expect((items.first as Map)['overdue'], isTrue);
    addTearDown(bridge.dispose);
  });

  test('仓储失败返回 Failure 且不写快照', () async {
    final bridge = FakeWidgetBridge();
    final publisher = WidgetPublisher(
      todos: _FailingTodoRepository(),
      categories: FakeCategoryRepository(),
      bridge: bridge,
      clock: FixedClock(now),
    );

    final result = await publisher.publish();

    expect(result, isA<Failure<int>>());
    expect(bridge.published, isEmpty);
    addTearDown(bridge.dispose);
  });

  test('仓储抛异常返回 Failure', () async {
    final bridge = FakeWidgetBridge();
    final publisher = WidgetPublisher(
      todos: _ThrowingTodoRepository(),
      categories: FakeCategoryRepository(),
      bridge: bridge,
      clock: FixedClock(now),
    );

    expect(await publisher.publish(), isA<Failure<int>>());
    addTearDown(bridge.dispose);
  });

  test('桥接失败或抛异常都返回 Failure（静默降级）', () async {
    final todos = FakeTodoRepository(now: now);
    final categories = FakeCategoryRepository();
    await categories.seedDefaults();
    final bridge = FakeWidgetBridge()
      ..publishFailure = Failure(StateError('no container'));
    var publisher = WidgetPublisher(
      todos: todos,
      categories: categories,
      bridge: bridge,
      clock: FixedClock(now),
    );
    expect(await publisher.publish(), isA<Failure<int>>());

    bridge
      ..publishFailure = null
      ..throwOnPublish = true;
    publisher = WidgetPublisher(
      todos: todos,
      categories: categories,
      bridge: bridge,
      clock: FixedClock(now),
    );
    expect(await publisher.publish(), isA<Failure<int>>());
    addTearDown(bridge.dispose);
  });
}

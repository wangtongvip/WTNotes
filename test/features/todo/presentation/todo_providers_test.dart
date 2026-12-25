import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';

import '../../../support/fake_repositories.dart';

void main() {
  late FakeTodoRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeTodoRepository();
    container = ProviderContainer(
      overrides: [todoRepositoryProvider.overrideWith((ref) async => repo)],
    );
  });

  tearDown(() => container.dispose());

  test('trashTodosProvider 只返回已删除事项', () async {
    final a = (await repo.create(title: 'A')).valueOrNull!;
    await repo.create(title: 'B');
    await repo.softDelete(a.id);

    final list = await container.read(trashTodosProvider.future);

    expect(list.map((e) => e.id), [a.id]);
  });

  test('trashTodosProvider 受关键字与分类筛选影响', () async {
    final a = (await repo.create(title: '周报', categoryId: 'c1')).valueOrNull!;
    final b = (await repo.create(title: '牛奶', categoryId: 'c1')).valueOrNull!;
    final c = (await repo.create(title: '周报', categoryId: 'c2')).valueOrNull!;
    for (final item in [a, b, c]) {
      await repo.softDelete(item.id);
    }

    container.read(trashFilterProvider.notifier).setKeyword('周报');
    final byKeyword = await container.read(trashTodosProvider.future);
    expect(byKeyword.map((e) => e.id).toSet(), {a.id, c.id});

    container.read(trashFilterProvider.notifier).clear();
    container.read(trashFilterProvider.notifier).setCategory('c1');
    final byCategory = await container.read(trashTodosProvider.future);
    expect(byCategory.map((e) => e.id).toSet(), {a.id, b.id});
  });

  test('trashCountProvider 不受筛选影响', () async {
    final a = (await repo.create(title: 'A')).valueOrNull!;
    final b = (await repo.create(title: 'B')).valueOrNull!;
    await repo.softDelete(a.id);
    await repo.softDelete(b.id);

    container.read(trashFilterProvider.notifier).setKeyword('不存在');

    expect(await container.read(trashCountProvider.future), 2);
    expect(await container.read(trashTodosProvider.future), isEmpty);
  });

  test('回收站为空时计数为 0', () async {
    await repo.create(title: 'A');

    expect(await container.read(trashCountProvider.future), 0);
  });

  test('回收站筛选条件与另外两页互相独立', () {
    container.read(trashFilterProvider.notifier).setKeyword('回收站');

    expect(container.read(todoFilterProvider).keyword, '');
    expect(container.read(completedFilterProvider).keyword, '');
  });
}

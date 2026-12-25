---
kind: external_dependency
name: Riverpod 状态管理
slug: riverpod
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### Riverpod
- 角色：Flutter 层的状态管理方案，替代 Bloc 以减少样板代码。
- 集成点：`lib/presentation` 层，不依赖 BuildContext，编译期安全。
- 稳定用法要点：所有 Provider 定义集中在 presentation 层，domain 层不感知其存在。
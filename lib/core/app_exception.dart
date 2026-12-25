/// 目标实体不存在。
class NotFoundException implements Exception {
  const NotFoundException(this.message);

  final String message;

  @override
  String toString() => 'NotFoundException: $message';
}

/// 调用方传入的参数不合法。
class InvalidArgumentException implements Exception {
  const InvalidArgumentException(this.message);

  final String message;

  @override
  String toString() => 'InvalidArgumentException: $message';
}

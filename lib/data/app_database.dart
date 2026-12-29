import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqflite.dart' show databaseFactory;
import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/data/position_helper.dart';

/// 数据库连接与 schema 管理。
class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 5;
  static const String defaultFileName = 'wtnotes.db';

  /// 打开数据库。[path] 与 [factory] 缺省时使用 sqflite 默认实现与默认目录。
  static Future<Database> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final resolved =
        path ?? p.join(await f.getDatabasesPath(), defaultFileName);
    return f.openDatabase(
      resolved,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async => _createSchema(db),
        onUpgrade: _migrate,
      ),
    );
  }

  static Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE todo_items (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        note TEXT,
        status INTEGER NOT NULL DEFAULT 0,
        due_date INTEGER,
        category_id TEXT,
        position INTEGER NOT NULL,
        completed_at INTEGER,
        completed_position INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_todo_active ON todo_items(deleted_at, status, position)',
    );
    await db.execute(
      'CREATE INDEX idx_todo_category ON todo_items(category_id)',
    );

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        position INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE reminder_schedules (
        id TEXT PRIMARY KEY,
        time_of_day TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE change_log (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        op TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_change_log_seq ON change_log(seq)');

    await _createSettingsTable(db);
    await _createItemReminderTable(db);
  }

  /// 应用级键值设置。新增于 schema 2。
  static Future<void> _createSettingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  /// 单条事项的提醒配置。新增于 schema 3。
  ///
  /// 每条事项最多一条未删除提醒，由部分唯一索引保证；软删除后可以重新插入。
  static Future<void> _createItemReminderTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS item_reminders (
        id TEXT PRIMARY KEY,
        todo_id TEXT NOT NULL,
        mode TEXT NOT NULL,
        at INTEGER,
        weekdays INTEGER NOT NULL DEFAULT 0,
        hour INTEGER NOT NULL,
        minute INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_item_reminder_todo
        ON item_reminders(todo_id) WHERE deleted_at IS NULL
    ''');
  }

  /// 迁移脚本。新增 schema 版本时在此按版本号追加分支。
  static Future<void> _migrate(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createSettingsTable(db);
    }
    if (oldVersion < 3) {
      await _createItemReminderTable(db);
    }
    // schema 4：completed_position。上次迁移可能已加列但版本号未写入（例如
    // 中途退出），因此以实际列是否存在为准，重复迁移保持幂等。
    if (!await _hasColumn(db, 'todo_items', 'completed_position')) {
      await db.execute(
        'ALTER TABLE todo_items ADD COLUMN completed_position INTEGER',
      );
    }
    if (oldVersion < 5) {
      await _backfillCompletedPositions(db);
    }
  }

  /// 检查表是否已有指定列。
  ///
  /// 上次迁移可能已执行加列但版本号未写入（例如中途退出），再次迁移时需要跳过
  /// `ALTER TABLE` 避免 duplicate column 错误。
  static Future<bool> _hasColumn(
    DatabaseExecutor db,
    String table,
    String column,
  ) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.any((row) => row['name'] == column);
  }

  /// 为已完成事项补齐 `completed_position`，保持迁移前的列表排列顺序。
  ///
  /// 排序与已完成列表展示一致：已有位置在前按降序，空位置在后按完成时间
  /// 倒序、id 升序。全部已有位置时不重写，以免破坏用户手动拖拽过的顺序。
  static Future<void> _backfillCompletedPositions(DatabaseExecutor db) async {
    final missing = await db.rawQuery(
      'SELECT 1 FROM todo_items '
      'WHERE status = 1 AND completed_position IS NULL LIMIT 1',
    );
    if (missing.isEmpty) return;

    final rows = await db.query(
      'todo_items',
      columns: ['id'],
      where: 'status = ?',
      whereArgs: [1],
      orderBy:
          'completed_position IS NULL, completed_position DESC, '
          'completed_at DESC, id ASC',
    );
    final positions = PositionHelper.rebalanced(rows.length).reversed
        .toList(growable: false);
    for (var i = 0; i < rows.length; i++) {
      await db.update(
        'todo_items',
        {'completed_position': positions[i]},
        where: 'id = ?',
        whereArgs: [rows[i]['id']],
      );
    }
  }
}

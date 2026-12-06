
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'todo.dart';

class DatabaseHelper {
  // 싱글턴 인스턴스
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  DatabaseHelper._init();

  // 데이터베이스 가져오기
  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initDB('taskflow.db');
    return _database!;
  }

  // 데이터베이스 초기화
  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    return await openDatabase(
      path,
      version: 5,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // Firebase 추가
          await db.execute('ALTER TABLE todos ADD COLUMN cloudId TEXT');
        }

        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE todos ADD COLUMN isSynced INTEGER NOT NULL DEFAULT 0',
          );

          await db.execute('''
            UPDATE todos
            SET isSynced = 1
            WHERE cloudId IS NOT NULL
          ''');
        }

        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE todos ADD COLUMN isDeleted INTEGER NOT NULL DEFAULT 0',
          );
        }

        if (oldVersion < 5) {
          final columns = await db.rawQuery('PRAGMA table_info(todos)');

          final hasIsDeleted = columns.any(
            (column) => column['name'] == 'isDeleted',
          );

          if (!hasIsDeleted) {
            await db.execute(
              'ALTER TABLE todos ADD COLUMN isDeleted INTEGER NOT NULL DEFAULT 0',
            );
          }
        }
      },
    );
  }

  // 테이블 생성
  Future<void> _createDB(
    Database db,
    int version,
  ) async {
    await db.execute('''
      CREATE TABLE todos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        isCompleted INTEGER NOT NULL DEFAULT 0,
        cloudId TEXT,
        isSynced INTEGER NOT NULL DEFAULT 0
        isDeleted INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  // 할 일 추가
  Future<int> insertTodo(Todo todo) async {
    final db = await database;

    return await db.insert(
      'todos',
      todo.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // 할 일 전체 조회
  Future<List<Todo>> getTodos() async {
    final db = await database;

    final result = await db.query(
      'todos',
      where: 'isDeleted = ?',
      whereArgs: [0],
    );

    return result.map((map) => Todo.fromMap(map)).toList();
  }

  // Firestore에서 가져온 할 일 저장 또는 갱신
  Future<void> upsertCloudTodo(Todo todo) async {
    final db = await database;

    final existing = await db.query(
      'todos',
      where: 'cloudId = ?',
      whereArgs: [todo.cloudId],
    );

    if (existing.isEmpty) {
      // 새로운 클라우드 데이터 저장
      final cloudTodo = todo.toMap();
      cloudTodo['isSynced'] = 1;

      await db.insert('todos', cloudTodo);
    } else {
      final localTodo = existing.first;

      // 로컬에서 삭제 또는 수정 대기 중이면 덮어쓰지 않음
      if (localTodo['isDeleted'] == 1 || localTodo['isSynced'] == 0) {
        return;
      }

      // 기존 데이터 갱신
      await db.update(
        'todos',
        {
          'title': todo.title,
          'isCompleted': todo.isCompleted ? 1 : 0,
          'isSynced': 1,
        },
        where: 'cloudId = ?',
        whereArgs: [todo.cloudId],
      );
    }
  }

  // 할 일 수정
  Future<int> updateTodo(Todo todo) async {
    final db = await database;

    return await db.update(
      'todos',
      todo.toMap(),
      where: 'id = ?',
      whereArgs: [todo.id],
    );  
  }

  // 할 일 삭제
  Future<int> deleteTodo(int id) async {
    final db = await database;

    return await db.update(
      'todos',
      {'isDeleted': 1, 'isSynced': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Todo?> getTodoById(int id) async {
    final db = await database;

    final result = await db.query(
      'todos',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return Todo.fromMap(result.first);
  }

  Future<void> updateSyncStatus(int id, bool isSynced) async {
    final db = await database;

    await db.update(
      'todos',
      {'isSynced': isSynced ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> removeTodoPermanently(int id) async {
    final db = await database;

    return await db.delete('todos', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Todo>> getUnsyncedTodos() async {
    final db = await database;

    final result = await db.query(
      'todos',
      where: 'isSynced = ?',
      whereArgs: [0],
    );

    return result.map((map) => Todo.fromMap(map)).toList();
  }
}

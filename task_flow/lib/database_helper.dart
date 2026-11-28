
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
      version: 2,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE todos ADD COLUMN cloudId TEXT');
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
        cloudId TEXT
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

    final maps = await db.query(
      'todos',
      orderBy: 'id DESC',
    );

    return maps.map((map) => Todo.fromMap(map)).toList();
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
      // 기존에 없는 할 일이면 추가
      await db.insert('todos', todo.toMap());
    } else {
      // 이미 존재하면 내용 갱신
      await db.update(
        'todos',
        {'title': todo.title, 'isCompleted': todo.isCompleted ? 1 : 0},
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

    return await db.delete(
      'todos',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}

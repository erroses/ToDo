import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';

import 'todo.dart';
import 'database_helper.dart';
import 'firestore_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  try {
    final credential = await FirebaseAuth.instance.signInAnonymously();

    print('익명 로그인 성공!');
    print('UID: ${credential.user?.uid}');
  } on FirebaseAuthException catch (e) {
    print('로그인 실패: ${e.code}');
    print('오류 내용: ${e.message}');
  }

  runApp(const TaskFlowApp());
}

class TaskFlowApp extends StatelessWidget {
  const TaskFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TaskFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const TodoPage(),
    );
  }
}

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

enum TodoFilter { all, incomplete, completed }

class _TodoPageState extends State<TodoPage> {
  TodoFilter currentFilter = TodoFilter.all;

  final List<Todo> todos = [];

  // 할 일 추가
  Future<void> addTodo(String title) async {
    // 1. SQLite에 먼저 저장
    final todo = Todo(title: title);

    final localId = await DatabaseHelper.instance.insertTodo(todo);

    // 2. Firestore에 저장
    try {
      final cloudId = await FirestoreService().addTodo(todo);

      // 3. Firestore 문서 ID를 SQLite에도 저장
      final updatedTodo = Todo(id: localId, title: title, cloudId: cloudId);

      await DatabaseHelper.instance.updateTodo(updatedTodo);

      print('Firestore 동기화 성공!');
      print('Cloud ID: $cloudId');
    } catch (e) {
      print('Firestore 저장 실패: $e');
      print('SQLite에는 정상적으로 저장되어 있습니다.');
    }

    // 4. 화면 갱신
    await loadTodos();
  }

  // 완료 상태 변경
  Future<void> toggleTodo(Todo todo) async {
    setState(() {
      todo.isCompleted = !todo.isCompleted;
    });

    // SQLite 업데이트
    await DatabaseHelper.instance.updateTodo(todo);

    // Firestore 업데이트
    try {
      await FirestoreService().updateTodo(todo);
      print('Firestore 완료 상태 동기화 성공!');
    } catch (e) {
      print('Firestore 완료 상태 동기화 실패: $e');
    }
}

  // 할 일 삭제
  Future<void> deleteTodo(Todo todo) async {
    // 1. 화면에서 제거
    setState(() {
      todos.remove(todo);
    });

    // 2. SQLite에서 삭제
    if (todo.id != null) {
      await DatabaseHelper.instance.deleteTodo(todo.id!);
    }

    // 3. Firestore에서 삭제
    try {
      await FirestoreService().deleteTodo(todo);
      print('Firestore 삭제 동기화 성공!');
    } catch (e) {
      print('Firestore 삭제 동기화 실패: $e');
    }
  }

  // 할 일 입력창
  void showAddDialog() {
    String inputText = '';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('새로운 할 일'),
          content: TextField(
            autofocus: true,
            maxLength: 200,
            onChanged: (value) {
              inputText = value;
            },
            decoration: const InputDecoration(
              hintText: '할 일을 입력하세요',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final title = inputText.trim();

                if (title.isEmpty) {
                  return;
                }

                addTodo(title);
                Navigator.pop(dialogContext);
              },
              child: const Text('추가'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TaskFlow',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '오늘의 할 일',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            const Text(
              '하나씩 완료해 봅시다!',
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),

            const SizedBox(height: 24),

            const Text(
              '할 일 목록',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('전체'),
                  selected: currentFilter == TodoFilter.all,
                  onSelected: (selected) {
                    setState(() {
                      currentFilter = TodoFilter.all;
                    });
                  },
                ),

                ChoiceChip(
                  label: const Text('미완료'),
                  selected: currentFilter == TodoFilter.incomplete,
                  onSelected: (selected) {
                    setState(() {
                      currentFilter = TodoFilter.incomplete;
                    });
                  },
                ),

                ChoiceChip(
                  label: const Text('완료'),
                  selected: currentFilter == TodoFilter.completed,
                  onSelected: (selected) {
                    setState(() {
                      currentFilter = TodoFilter.completed;
                    });
                  },
                ),
              ],
            ),

            const SizedBox(height: 12),

            Expanded(
              child: ListView.builder(
                itemCount: filteredTodos.length,
                itemBuilder: (context, index) {
                  final todo = filteredTodos[index];

                  return Dismissible(
                    key: ObjectKey(todo),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    onDismissed: (direction) async {
                      await deleteTodo(todo);

                      if (!mounted) return;
                      
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('할 일이 삭제되었습니다.')),
                      );
                    },
                    child: TodoItem(todo: todo, onTap: () => toggleTodo(todo)),
                  );
                },
              ),
            ),
          ],
        ),
      ),

      floatingActionButton: FloatingActionButton(
        onPressed: showAddDialog,
        child: const Icon(Icons.add),
      ),
    );
  }

  List<Todo> get filteredTodos {
    switch (currentFilter) {
      case TodoFilter.all:
        return todos;

      case TodoFilter.incomplete:
        return todos.where((todo) => !todo.isCompleted).toList();

      case TodoFilter.completed:
        return todos.where((todo) => todo.isCompleted).toList();
    }
  }

  @override
  void initState() {
    super.initState();
    initializeTodos();
  }

  Future<void> initializeTodos() async {
    try {
      // 1. Firestore 데이터 가져오기
      final cloudTodos = await FirestoreService().getTodos();

      // 2. Firestore 데이터를 SQLite에 반영
      for (final todo in cloudTodos) {
        await DatabaseHelper.instance.upsertCloudTodo(todo);
      }

      // 3. SQLite의 모든 할 일 가져오기
      final localTodos = await DatabaseHelper.instance.getTodos();

      // 4. cloudId가 없는 할 일만 Firestore에 업로드
      for (final todo in localTodos) {
        if (todo.cloudId == null) {
          final cloudId = await FirestoreService().addTodo(todo);

          // 5. 발급받은 문서 ID를 SQLite에 저장
          final updatedTodo = Todo(
            id: todo.id,
            title: todo.title,
            isCompleted: todo.isCompleted,
            cloudId: cloudId,
          );

          await DatabaseHelper.instance.updateTodo(updatedTodo);

          print('기존 할 일 업로드 성공: ${todo.title}');
          print('Cloud ID: $cloudId');
        }
      }

      print('전체 동기화 완료!');
    } catch (e) {
      print('동기화 실패: $e');
    }

    // 6. SQLite에서 목록 갱신
    await loadTodos();
  }
  Future<void> loadTodos() async {
    final loadedTodos = await DatabaseHelper.instance.getTodos();

    if (!mounted) return;

    setState(() {
      todos
        ..clear()
        ..addAll(loadedTodos);
    });
  }
}

class TodoItem extends StatelessWidget {
  final Todo todo;
  final VoidCallback onTap;

  const TodoItem({super.key, required this.todo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: IconButton(
          onPressed: onTap,
          icon: Icon(
            todo.isCompleted
                ? Icons.check_circle
                : Icons.radio_button_unchecked,
            color: todo.isCompleted ? Colors.green : Colors.indigo,
          ),
        ),
        title: Text(
          todo.title,
          style: TextStyle(
            decoration: todo.isCompleted
                ? TextDecoration.lineThrough
                : TextDecoration.none,
            color: todo.isCompleted ? Colors.grey : null,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

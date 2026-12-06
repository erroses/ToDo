import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';

import 'todo.dart';
import 'database_helper.dart';
import 'firestore_service.dart';
import 'ocr_service.dart';

import 'settings_page.dart';

enum TodoFilter { all, incomplete, completed }

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase 초기화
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

// 앱 전체 설정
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

// 메인 페이지
class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  TodoFilter currentFilter = TodoFilter.all;

  final List<Todo> todos = [];
  final OcrService ocrService = OcrService();

  bool isSyncing = false;
  bool isSyncRequested = false;

  // 할 일 추가
  Future<void> addTodo(String title) async {
    // 1. SQLite에 먼저 저장
    final todo = Todo(title: title);

    await DatabaseHelper.instance.insertTodo(todo);

    // 2. 즉시 화면 갱신
    await loadTodos();

    print('SQLite 저장 성공!');

    // 3. 백그라운드에서 Firestore 동기화 시도
    syncPendingTodos();
  }

  // 완료 상태 변경
  Future<void> toggleTodo(Todo todo) async {
    // 1. 화면 상태 변경
    setState(() {
      todo.isCompleted = !todo.isCompleted;
    });

    // 2. SQLite에 저장하고 동기화 대기 상태로 변경
    todo.isSynced = false;

    await DatabaseHelper.instance.updateTodo(todo);

    // 3. Firebase 동기화 시도
    await syncPendingTodos();
  }

  Future<void> editTodo(Todo todo, String newTitle) async {
    // 1. 제목 변경
    todo.title = newTitle;

    // 2. Firebase 재동기화 대상으로 표시
    todo.isSynced = false;

    // 3. SQLite에 저장
    await DatabaseHelper.instance.updateTodo(todo);

    // 4. 화면 갱신
    await loadTodos();

    // 5. Firebase 동기화 시도
    await syncPendingTodos();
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

  Future<bool> syncPendingTodos() async {
    if (isSyncing) {
      isSyncRequested = true;
      return false;
    }

    isSyncing = true;
    bool isSuccess = true;

    try {
      final unsyncedTodos = await DatabaseHelper.instance.getUnsyncedTodos();

      for (final todo in unsyncedTodos) {
        try {
          if (todo.isDeleted) {
            // Firebase에서 삭제
            if (todo.cloudId != null) {
              await FirestoreService().deleteTodo(todo);
            }

            // Firebase 삭제 성공 후 SQLite에서도 실제 삭제
            await DatabaseHelper.instance.removeTodoPermanently(todo.id!);

            print('삭제 동기화 성공: ${todo.title}');
          } else {
            // 일반 할 일 동기화
            await FirestoreService().syncTodo(todo);

            if (todo.id != null) {
              //await DatabaseHelper.instance.updateTodo(todo);
              //await DatabaseHelper.instance.updateSyncStatus(todo.id!, true);
              final latestTodo = await DatabaseHelper.instance.getTodoById(
                todo.id!,
              );

              if (latestTodo != null &&
                  !latestTodo.isDeleted &&
                  todo.title == latestTodo.title &&
                  todo.isCompleted == latestTodo.isCompleted) {
                latestTodo.cloudId = todo.cloudId;

                await DatabaseHelper.instance.updateTodo(latestTodo);
                await DatabaseHelper.instance.updateSyncStatus(todo.id!, true);

                print('동기화 성공: ${todo.title}');
              }
            }
          }
        } catch (e) {
          isSuccess = false;
          print('동기화 실패: ${todo.title} / $e');
        }
      }
    } finally {
      isSyncing = false;

      if (isSyncRequested) {
        isSyncRequested = false;
        await syncPendingTodos();
      }
    }

    return isSuccess;
  }

  Future<void> testOcr() async {
    final text = await ocrService.pickImageAndRecognizeText();

    if (!mounted || text == null) return;

    final controller = TextEditingController(text: text);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('OCR 인식 결과'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          minLines: 3,
          decoration: const InputDecoration(
            hintText: '인식된 텍스트를 수정하세요.',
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
          TextButton(
            onPressed: () async {
              final todos = controller.text
                  .split(RegExp(r'\r?\n'))
                  .map((line) => line.trim())
                  .where((line) => line.isNotEmpty)
                  .toList();

              if (todos.isEmpty) return;

              Navigator.pop(dialogContext);

              for (final todo in todos) {
                await addTodo(todo);
              }

              controller.dispose();
            },

            child: const Text('할 일 추가'),
          ),
        ],
      ),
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
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsPage(onSync: syncAllTodos),
                ),
              );
            },
            icon: const Icon(Icons.settings),
          ),
        ],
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

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: testOcr,
                icon: const Icon(Icons.document_scanner),
                label: const Text('사진에서 할 일 가져오기'),
              ),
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
                    child: TodoItem(
                      todo: todo,
                      onTap: () {
                        toggleTodo(todo);
                      },
                      onDelete: () {
                        deleteTodo(todo);
                      },
                      onEdit: (newTitle) {
                        return editTodo(todo, newTitle);
                      },
                    ),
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
    // 1. SQLite 데이터를 먼저 화면에 표시
    await loadTodos();

    // 2. 동기화 대기 데이터 먼저 업로드
    await syncPendingTodos();

    // 3. Firestore에서 데이터 가져오기
    try {
      final cloudTodos = await FirestoreService().getTodos();

      for (final todo in cloudTodos) {
        await DatabaseHelper.instance.upsertCloudTodo(todo);
      }

      print('Firestore 다운로드 완료!');
    } catch (e) {
      print('Firestore 다운로드 실패: $e');
    }

    // 4. 최종 화면 갱신
    await loadTodos();
  }

  Future<void> syncAllTodos() async {
    // 1. 로컬 데이터 업로드
    final uploadSuccess = await syncPendingTodos();

    // 2. Firebase 데이터 다운로드
    try {
      final cloudTodos = await FirestoreService().getTodos();

      for (final todo in cloudTodos) {
        await DatabaseHelper.instance.upsertCloudTodo(todo);
      }

      // 3. 화면 갱신
      await loadTodos();

      if (!mounted) return;

      // 4. 동기화 결과 표시
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            uploadSuccess ? '동기화가 완료되었습니다.' : '일부 데이터의 동기화에 실패했습니다.',
          ),
        ),
      );
    } catch (e) {
      print('클라우드 동기화 실패: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('클라우드 동기화에 실패했습니다.')));
    }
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
  final VoidCallback onDelete;

  final Future<void> Function(String title) onEdit;

  const TodoItem({
    super.key,
    required this.todo,
    required this.onTap,
    required this.onDelete,
    required this.onEdit,
  });

  void showEditDialog(BuildContext context) {
    final controller = TextEditingController(text: todo.title);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('할 일 수정'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '할 일 제목을 입력하세요'),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () async {
                final newTitle = controller.text.trim();

                if (newTitle.isEmpty || newTitle.length > 200) {
                  return;
                }

                await onEdit(newTitle);

                if (!context.mounted) return;
                Navigator.pop(context);
              },
              child: const Text('저장'),
            ),
          ],
        );
      },
    );
  }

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

        onLongPress: () {
          showModalBottomSheet(
            context: context,
            builder: (context) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.edit),
                    title: const Text('수정하기'),
                    onTap: () {
                      Navigator.pop(context);
                      showEditDialog(context);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete, color: Colors.red),
                    title: const Text('삭제하기'),
                    onTap: () {
                      Navigator.pop(context);
                      onDelete();
                    },
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

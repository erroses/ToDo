import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';

import 'todo.dart';
import 'database_helper.dart';
import 'firestore_helper.dart';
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

/// 앱 전체 기본 설정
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

/// 메인 페이지
class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

///
class _TodoPageState extends State<TodoPage> {
  TodoFilter currentFilter = TodoFilter.all;

  final List<Todo> todos = [];
  final OcrService ocrService = OcrService();

  bool isSyncing = false;
  bool isSyncRequested = false;

  /// 할 일 추가 함수
  Future<void> addTodo(String title) async {
    final todo = Todo(title: title);

    await DatabaseHelper.instance.insertTodo(todo);
    await loadTodos();

    syncPendingTodos();
  }

  /// 완료 상태 변경 함수
  Future<void> toggleTodo(Todo todo) async {
    setState(() {
      todo.isCompleted = !todo.isCompleted;
    });

    todo.isSynced = false;

    await DatabaseHelper.instance.updateTodo(todo);
    await syncPendingTodos();
  }

  /// 할 일 제목 수정 함수
  Future<void> editTodo(Todo todo, String newTitle) async {
    todo.title = newTitle;
    todo.isSynced = false;

    await DatabaseHelper.instance.updateTodo(todo);
    await loadTodos();
    await syncPendingTodos();
  }

  /// 할 일 삭제 함수
  Future<void> deleteTodo(Todo todo) async {
    setState(() {
      todos.remove(todo);
    });

    if (todo.id != null) {
      await DatabaseHelper.instance.deleteTodo(todo.id!);
    }

    await syncPendingTodos();
  }

  /// Firebase와 연동 함수
  Future<bool> syncPendingTodos() async {
    /// 동기화 중이면 대기
    if (isSyncing) {
      isSyncRequested = true;
      return false;
    }

    isSyncing = true;
    bool isSuccess = true;

    try {
      do {
        isSyncRequested = false;

        final unsyncedTodos = await DatabaseHelper.instance.getUnsyncedTodos();

        for (final todo in unsyncedTodos) {
          try {
            print(
              // 테스트 코드
              '업로드 대상: id=${todo.id}, '
              'title=${todo.title}, cloudId=${todo.cloudId}',
            );

            if (todo.isDeleted) {
              // Firebase에서 삭제
              if (todo.cloudId != null) {
                await FirestoreHelper().deleteTodo(todo);
              }

              // SQLite에서도 삭제
              await DatabaseHelper.instance.removeTodoPermanently(todo.id!);

              print('삭제 동기화 성공: ${todo.title}');
            } else {
              // 일반 할 일 동기화
              await FirestoreHelper().syncTodo(todo);

              print(
                // 테스트 코드
                '업로드 완료: id=${todo.id}, '
                'title=${todo.title}, cloudId=${todo.cloudId}',
              );

              if (todo.id != null) {
                final latestTodo = await DatabaseHelper.instance.getTodoById(
                  todo.id!,
                );

                // 내용물이 같은지 확인
                if (latestTodo != null &&
                    !latestTodo.isDeleted &&
                    todo.hasSameContent(latestTodo)) {
                  latestTodo.cloudId = todo.cloudId;

                  await DatabaseHelper.instance.updateTodo(latestTodo);
                  await DatabaseHelper.instance.updateSyncStatus(
                    todo.id!,
                    true,
                  );

                  print('동기화 성공: ${todo.title}');
                }
              }
            }
          } catch (e) {
            isSuccess = false;
            print('동기화 실패: ${todo.title} / $e');
          }
        }
      } while (isSyncRequested);
    } finally {
      isSyncing = false;
    }

    return isSuccess;
  }

  /// OCR 결과창 함수
  Future<void> scanTodos() async {
    final text = await ocrService.pickImageAndRecognizeText();

    if (!mounted || text == null) return;

    final controller = TextEditingController(text: text);

    // 알림창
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

  // 할 일 입력창
  void showAddDialog() {
    String inputText = '';

    // 입력창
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
                onPressed: scanTodos,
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

  /// 할 일 필터링 함수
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
    await loadTodos(); // SQLite 데이터 표시
    await syncPendingTodos();

    // Firebase와 SQLite 데이터 연결
    try {
      final cloudTodos = await FirestoreHelper().getTodos();

      for (final todo in cloudTodos) {
        await DatabaseHelper.instance.upsertCloudTodo(todo);
      }

      print('Firestore 다운로드 완료!');
    } catch (e) {
      print('Firestore 다운로드 실패: $e');
    }

    // 최종 화면 갱신
    await loadTodos();
  }

  Future<void> syncAllTodos() async {
    // 로컬 데이터 업로드
    final uploadSuccess = await syncPendingTodos();

    // Firebase 데이터 다운
    try {
      final cloudTodos = await FirestoreHelper().getTodos();

      for (final todo in cloudTodos) {
        await DatabaseHelper.instance.upsertCloudTodo(todo);
      }

      // 화면 갱신
      await loadTodos();

      if (!mounted) return;

      // 동기화 결과 표시
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            uploadSuccess ? '동기화가 완료되었습니다.' : '일부 데이터의 동기화에 실패했습니다.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('클라우드 동기화에 실패했습니다.')));
    }
  }

  /// 화면 갱신 함수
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

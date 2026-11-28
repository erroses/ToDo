
import 'package:material_ui/material_ui.dart';
import 'todo.dart';

void main() {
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

  final List<Todo> todos = [
    Todo(title: 'Flutter 공부하기'),
    Todo(title: '과제 제출하기'),
    Todo(title: '운동하기'),
  ];

  // 할 일 추가
  void addTodo(String title) {
    setState(() {
      todos.add(Todo(title: title));
    });
  }

  // 완료 상태 변경
  void toggleTodo(int index) {
    setState(() {
      todos[index].isCompleted = !todos[index].isCompleted;
    });
  }

  // 할 일 삭제
  void deleteTodo(int index) {
    setState(() {
      todos.removeAt(index);
    });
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
                    onDismissed: (direction) {
                      deleteTodo(index);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('할 일이 삭제되었습니다.')),
                      );
                    },
                    child: TodoItem(todo: todo, onTap: () => toggleTodo(index)),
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

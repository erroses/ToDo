class Todo {
  final int? id;
  String title;
  bool isCompleted;

  Todo({
    this.id,
    required this.title,
    this.isCompleted = false,
  });

  // Todo 객체를 Map으로 변환
  Map<String, dynamic> toMap() {
    return {'id': id, 'title': title, 'isCompleted': isCompleted ? 1 : 0};
  }

  // Map을 Todo 객체로 변환
  factory Todo.fromMap(Map<String, dynamic> map) {
    return Todo(
      id: map['id'],
      title: map['title'],
      isCompleted: map['isCompleted'] == 1,
    );
  }
}
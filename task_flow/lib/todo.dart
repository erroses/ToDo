
class Todo {
  final int? id;
  String title;
  bool isCompleted;
  String? cloudId;

  Todo({
    this.id,
    required this.title,
    this.isCompleted = false,
    this.cloudId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'cloudId': cloudId,
    };
  }

  factory Todo.fromMap(Map<String, dynamic> map) {
    return Todo(
      id: map['id'],
      title: map['title'],
      isCompleted: map['isCompleted'] == 1,
      cloudId: map['cloudId'],
    );
  }
}


class Todo {
  final int? id;
  String title;
  bool isCompleted;
  bool isDeleted;
  String? cloudId;
  bool isSynced;

  Todo({
    this.id,
    required this.title,
    this.isCompleted = false,
    this.isDeleted = false,
    this.cloudId,
    this.isSynced = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'isDeleted': isDeleted ? 1 : 0,
      'cloudId': cloudId,
      'isSynced': isSynced ? 1 : 0,
    };
  }

  factory Todo.fromMap(Map<String, dynamic> map) {
    return Todo(
      id: map['id'],
      title: map['title'],
      isCompleted: map['isCompleted'] == 1,
      isDeleted: map['isDeleted'] == 1,
      cloudId: map['cloudId'],
      isSynced: map['isSynced'] == 1,
    );
  }
}

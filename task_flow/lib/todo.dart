class Todo {
  final int? id; // SQLite에서 사용하는 고유 ID
  String? cloudId; // Firestore에서 사용하는 문서 ID

  String title; // 할 일 제목
  bool isCompleted; // 완료 여부

  bool isDeleted; // 삭제 처리 여부
  bool isSynced; // 클라우드와 동기화 여부

  Todo({
    this.id,
    this.cloudId,
    required this.title,
    this.isCompleted = false,
    this.isDeleted = false,
    this.isSynced = false,
  });

  /// Todo -> Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'cloudId': cloudId,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'isDeleted': isDeleted ? 1 : 0,
      'isSynced': isSynced ? 1 : 0,
    };
  }

  /// Map -> Todo
  factory Todo.fromMap(Map<String, dynamic> map) {
    return Todo(
      id: map['id'],
      cloudId: map['cloudId'],
      title: map['title'],
      isCompleted: map['isCompleted'] == 1,
      isDeleted: map['isDeleted'] == 1,
      isSynced: map['isSynced'] == 1,
    );
  }

  /// 내용물이 같은지 검사
  bool hasSameContent(Todo other) {
    return title == other.title &&
        isCompleted == other.isCompleted &&
        isDeleted == other.isDeleted;
  }
}

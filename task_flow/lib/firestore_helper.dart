
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'todo.dart';

/// Firebase 도우미
class FirestoreHelper {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 현재 로그인한 사용자의 할 일 컬렉션
  CollectionReference<Map<String, dynamic>> get _todosCollection {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return _db.collection('users').doc(uid).collection('todos');
  }

  /// 할 일 추가
  Future<String> addTodo(Todo todo) async {
    final doc = await _todosCollection.add({
      'title': todo.title,
      'isCompleted': todo.isCompleted,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return doc.id;
  }

  /// 할 일 수정
  Future<void> updateTodo(Todo todo) async {
    if (todo.cloudId == null) {
      throw StateError('Firestore 문서 ID가 없습니다.');
    }

    await _todosCollection.doc(todo.cloudId).update({
      'title': todo.title,
      'isCompleted': todo.isCompleted,
    });
  }

  /// 할 일 삭제
  Future<void> deleteTodo(Todo todo) async {
    if (todo.cloudId == null) {
      throw StateError('Firestore 문서 ID가 없습니다.');
    }

    await _todosCollection.doc(todo.cloudId).delete();
  }

  /// 할 일 전체 조회
  Future<List<Todo>> getTodos() async {
    final snapshot = await _todosCollection.get();

    return snapshot.docs.map((doc) {
      final data = doc.data();

      return Todo(
        title: data['title'],
        isCompleted: data['isCompleted'] ?? false,
        cloudId: doc.id,
      );
    }).toList();
  }

  /// 할 일 동기화
  Future<void> syncTodo(Todo todo) async {
    if (todo.cloudId != null) {
      await updateTodo(todo);
      return;
    }

    if (todo.id == null) {
      throw StateError('SQLite ID가 없습니다.');
    }

    final cloudId = 'local_${todo.id}';

    await _todosCollection.doc(cloudId).set({
      'title': todo.title,
      'isCompleted': todo.isCompleted,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    todo.cloudId = cloudId;
  }
}

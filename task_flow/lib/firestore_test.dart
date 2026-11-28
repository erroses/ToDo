import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreTest {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  // 테스트 데이터 저장
  Future<void> addTestData() async {
    await db.collection('test').add({
      'message': 'Hello TaskFlow!',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // 테스트 데이터 읽기
  Future<void> getTestData() async {
    final snapshot = await db.collection('test').get();

    for (var doc in snapshot.docs) {
      print(doc.data());
    }
  }
}
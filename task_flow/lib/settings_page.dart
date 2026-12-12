import 'package:material_ui/material_ui.dart';

/// 설정 페이지
class SettingsPage extends StatefulWidget {
  final Future<void> Function() onSync;

  const SettingsPage({
    super.key,
    required this.onSync,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool isSyncing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '데이터 관리',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 12),
          const ListTile(
            leading: Icon(Icons.storage),
            title: Text('로컬 저장'),
            subtitle: Text('기기 내부에 할 일 데이터를 저장합니다.'),
          ),

          const Divider(),

          ListTile(
            leading: const Icon(Icons.cloud),
            title: const Text('클라우드 동기화'),
            subtitle: const Text('Firebase와 데이터를 동기화합니다.'),
            trailing: isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: isSyncing
                ? null
                : () async {
                    setState(() {
                      isSyncing = true;
                    });

                    await widget.onSync();

                    if (!mounted) return;

                    setState(() {
                      isSyncing = false;
                    });
                  },
          ),

          const Divider(),
          const SizedBox(height: 24),
          const Text(
            '계정',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const ListTile(
            leading: Icon(Icons.person),
            title: Text('로그인 정보'),
            subtitle: Text('Firebase 익명 로그인'),
          ),

          const Divider(),
          const SizedBox(height: 24),

          const Text(
            '앱 정보',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('TaskFlow'),
            subtitle: Text('앱 버전 정보'),
          ),
        ],
      ),
    );
  }
}

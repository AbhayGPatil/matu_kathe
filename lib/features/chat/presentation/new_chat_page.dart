// TODO Implement this library.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/controllers/auth_notifier.dart';
import '../controllers/chat_list_notifier.dart';
import '../data/chat_api.dart';
import 'chat_room_page.dart';

class NewChatPage extends ConsumerStatefulWidget {
  const NewChatPage({super.key});

  @override
  ConsumerState<NewChatPage> createState() => _NewChatPageState();
}

class _NewChatPageState extends ConsumerState<NewChatPage> {
  final _q = TextEditingController();
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadUsers());
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final a = ref.read(authNotifierProvider);
    if (a is! AuthAuthed) return;

    setState(() {
      _loading = true;
      _err = null;
    });

    try {
      final res = await ref
          .read(chatApiProvider)
          .getChatUsers(jwt: a.accessToken);

      // expected: { success:true, data:{ users:[...] } }
      final data = (res.data as Map);
      final users = ((data['data'] as Map)['users'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      // Remove myself from list
      users.removeWhere((u) => (u['id']?.toString() ?? '') == a.userId);

      setState(() {
        _all = users;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _err = "Failed to load users";
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final s = _q.text.trim().toLowerCase();
    if (s.isEmpty) return _all;
    return _all.where((u) {
      final username = (u['username'] ?? '').toString().toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      return username.contains(s) || email.contains(s);
    }).toList();
  }

  Future<void> _startChat(Map<String, dynamic> user) async {
    final a = ref.read(authNotifierProvider);
    if (a is! AuthAuthed) return;

    final otherId = user['id'];
    if (otherId == null) return;

    try {
      final res = await ref
          .read(chatApiProvider)
          .createChat(jwt: a.accessToken, participantIds: [otherId]);

      final body = res.data as Map;
      if (body['success'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(body['message']?.toString() ?? 'Create chat failed'),
          ),
        );
        return;
      }

      // backend may return chat in data.chat or data
      final data = body['data'];
      final chat = (data is Map && data['chat'] is Map) ? data['chat'] : data;

      final chatId = (chat['id'] ?? chat['chatId']).toString();
      final title = (user['username'] ?? user['email'] ?? 'Chat').toString();

      // refresh chat list so it appears immediately
      await ref
          .read(chatListNotifierProvider.notifier)
          .loadChats(a.accessToken);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ChatRoomPage(chatId: chatId, title: title),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to create chat')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;

    return Scaffold(
      appBar: AppBar(title: const Text("New chat")),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: "Search username or email",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _err != null
                  ? Center(child: Text(_err!))
                  : list.isEmpty
                  ? const Center(child: Text("No users found"))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final u = list[i];
                        final username = (u['username'] ?? '').toString();
                        final email = (u['email'] ?? '').toString();

                        return ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              username.isNotEmpty
                                  ? username[0].toUpperCase()
                                  : '?',
                            ),
                          ),
                          title: Text(username.isNotEmpty ? username : email),
                          subtitle: Text(email),
                          onTap: () => _startChat(u),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matu_kathe/features/chat/controllers/socket_notifier.dart';

import '../../auth/controllers/auth_notifier.dart';
import '../controllers/chat_list_notifier.dart';
import 'chat_room_page.dart';
import 'new_chat_page.dart';

class ChatListPage extends ConsumerStatefulWidget {
  const ChatListPage({super.key});

  @override
  ConsumerState<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends ConsumerState<ChatListPage> {
  @override
  void initState() {
    super.initState();

    // load chats after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = ref.read(authNotifierProvider);
      if (auth is AuthAuthed) {
        ref.read(socketNotifierProvider.notifier).connect(auth.accessToken);
        ref.read(chatListNotifierProvider.notifier).loadChats(auth.accessToken);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final st = ref.watch(chatListNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Chats"),
        actions: [
          IconButton(
            tooltip: "Refresh",
            onPressed: () {
              final a = ref.read(authNotifierProvider);
              if (a is AuthAuthed) {
                ref
                    .read(chatListNotifierProvider.notifier)
                    .loadChats(a.accessToken);
              }
            },
            icon: const Icon(Icons.refresh),
          ),

          IconButton(
            tooltip: "Logout",
            onPressed: () => ref.read(authNotifierProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: switch (auth) {
        AuthAuthed() => _Body(st: st),
        AuthLoading() => const Center(child: CircularProgressIndicator()),
        _ => const Center(child: Text("Please login")),
      },
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const NewChatPage()));
        },
        child: const Icon(Icons.chat),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final ChatListState st;

  const _Body({required this.st});

  @override
  Widget build(BuildContext context) {
    if (st.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (st.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(st.error!, textAlign: TextAlign.center),
        ),
      );
    }

    if (st.chats.isEmpty) {
      return const Center(child: Text("No chats yet"));
    }

    return ListView.separated(
      itemCount: st.chats.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final c = st.chats[i];

        return ListTile(
          leading: CircleAvatar(
            child: Text((c.title.isNotEmpty ? c.title[0] : "?").toUpperCase()),
          ),
          title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            c.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ChatRoomPage(
                  chatId: c.chatId,
                  title: c.title, // ✅ required param
                ),
              ),
            );
          },
        );
      },
    );
  }
}

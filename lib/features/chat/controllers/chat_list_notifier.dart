import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/controllers/auth_notifier.dart';
import '../../../providers.dart';
import '../data/models.dart';

class ChatListState {
  final bool loading;
  final String? error;
  final List<ChatListItem> chats;

  const ChatListState({
    required this.loading,
    required this.error,
    required this.chats,
  });

  factory ChatListState.initial() =>
      const ChatListState(loading: false, error: null, chats: []);

  ChatListState copyWith({
    bool? loading,
    String? error,
    List<ChatListItem>? chats,
  }) {
    return ChatListState(
      loading: loading ?? this.loading,
      error: error,
      chats: chats ?? this.chats,
    );
  }
}

class ChatListNotifier extends Notifier<ChatListState> {
  @override
  ChatListState build() => ChatListState.initial();

  Future<void> loadChats(String jwt) async {
    state = state.copyWith(loading: true, error: null);

    try {
      // ✅ get API from providers.dart (single source of truth)
      final api = ref.read(chatApiProvider);
      final res = await api.getChats(jwt: jwt);

      print("🟢 GET /api/chats status: ${res.statusCode}");
      print("🟢 GET /api/chats data: ${res.data}");

      final auth = ref.read(authNotifierProvider);
      final myUserId = auth is AuthAuthed ? auth.userId : "";
      print("🟡 Current userId for chat resolution: $myUserId");

      final rawList = _extractChatsList(res.data);

      final chats = rawList
          .whereType<Map>()
          .map(
            (e) => ChatListItem.fromApiJson(
              Map<String, dynamic>.from(e as Map),
              myUserId: myUserId,
            ),
          )
          .toList();

      chats.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      state = state.copyWith(loading: false, error: null, chats: chats);
    } on DioException catch (e) {
      print("❌ GET /api/chats DioException: ${e.type} ${e.message}");
      print("❌ status: ${e.response?.statusCode}");
      print("❌ data: ${e.response?.data}");

      final msg = (e.response?.data is Map)
          ? (e.response?.data["message"]?.toString())
          : null;

      state = state.copyWith(
        loading: false,
        error: msg ?? "Failed to load chats",
      );
    } catch (e) {
      print("❌ GET /api/chats unknown error: $e");
      state = state.copyWith(loading: false, error: "Failed to load chats");
    }
  }

  /// Backend: { success: true, data: { chats: [ ... ] } }
  List<dynamic> _extractChatsList(dynamic data) {
    if (data is Map) {
      final d = data["data"];
      if (d is Map) {
        final chats = d["chats"];
        if (chats is List) return chats;
      }
    }
    return [];
  }
}

final chatListNotifierProvider =
    NotifierProvider<ChatListNotifier, ChatListState>(ChatListNotifier.new);

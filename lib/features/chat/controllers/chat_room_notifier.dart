import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers.dart';
import '../../auth/controllers/auth_notifier.dart';
import '../data/models.dart';

class ChatRoomState {
  final List<ChatMessage> messages;
  final bool connected;
  final bool loading;
  final String? error;

  const ChatRoomState({
    required this.messages,
    required this.connected,
    required this.loading,
    required this.error,
  });

  ChatRoomState copyWith({
    List<ChatMessage>? messages,
    bool? connected,
    bool? loading,
    String? error,
  }) {
    return ChatRoomState(
      messages: messages ?? this.messages,
      connected: connected ?? this.connected,
      loading: loading ?? this.loading,
      error: error,
    );
  }
}

class ChatRoomNotifier extends FamilyNotifier<ChatRoomState, String> {
  StreamSubscription? _recvSub;
  StreamSubscription? _ackSub;
  StreamSubscription? _connSub;
  final Map<String, Timer> _ackTimers = {}; // clientMessageId -> timer

  @override
  ChatRoomState build(String chatId) {
    final socket = ref.read(socketServiceProvider);

    // ✅ start in loading state
    state = ChatRoomState(
      messages: const [],
      connected: socket.isConnected,
      loading: true,
      error: null,
    );

    // ✅ load history once (HTTP)
    _loadInitialMessages(chatId);

    // ✅ receive_message (socket)
    _recvSub = socket.onReceive.listen((payload) {
      final incomingChatId =
          (payload["chatId"] ?? payload["chat_id"] ?? payload["chat"] ?? "")
              .toString();
      if (incomingChatId != chatId) return;

      final msg = ChatMessage.fromReceiveJson(
        Map<String, dynamic>.from(payload),
      );

      // ✅ prevent duplicates
      final exists = state.messages.any((m) {
        if (msg.serverMessageId != null &&
            m.serverMessageId != null &&
            m.serverMessageId == msg.serverMessageId) {
          return true;
        }
        return m.clientMessageId == msg.clientMessageId;
      });
      if (exists) return;

      state = state.copyWith(messages: [...state.messages, msg]);
    });

    // ✅ message_ack (socket) -> reconcile optimistic message
    _ackSub = socket.onAck.listen((payload) {
      final map = Map<String, dynamic>.from(payload);

      final clientId =
          (map["localId"] ?? map["clientMessageId"] ?? map["messageUuid"])
              ?.toString();

      final serverId = (map["serverMessageId"] ?? map["id"])?.toString();

      if (clientId == null || clientId.isEmpty) return;

      final idx = state.messages.indexWhere(
        (m) => m.clientMessageId == clientId,
      );
      if (idx == -1) return;

      // stop fail timer
      _ackTimers.remove(clientId)?.cancel();

      final statusStr = map["status"]?.toString() ?? "sent";
      final nextStatus = switch (statusStr) {
        "sent" => MessageStatus.sent,
        "delivered" => MessageStatus.delivered,
        "read" => MessageStatus.read,
        _ => MessageStatus.sent,
      };

      final createdAtRaw = (map["createdAt"] ?? map["created_at"])?.toString();
      DateTime createdAt = state.messages[idx].createdAt;
      if (createdAtRaw != null && createdAtRaw.isNotEmpty) {
        try {
          createdAt = DateTime.parse(createdAtRaw);
        } catch (_) {}
      }

      final updated = [...state.messages];
      updated[idx] = updated[idx].copyWith(
        serverMessageId: serverId ?? updated[idx].serverMessageId,
        status: nextStatus,
        createdAt: createdAt,
      );

      state = state.copyWith(messages: updated);
    });

    // ✅ socket connected status
    _connSub = socket.onConnected.listen((isConn) {
      state = state.copyWith(connected: isConn);
    });

    ref.onDispose(() {
      _recvSub?.cancel();
      _ackSub?.cancel();
      _connSub?.cancel();
      for (final t in _ackTimers.values) {
        t.cancel();
      }
      _ackTimers.clear();
    });

    return state;
  }

  Future<void> _loadInitialMessages(String chatId) async {
    final auth = ref.read(authNotifierProvider);
    if (auth is! AuthAuthed) return;

    state = state.copyWith(loading: true, error: null);

    try {
      final res = await ref
          .read(chatApiProvider)
          .getMessages(
            jwt: auth.accessToken,
            chatId: chatId,
            limit: 200,
            offset: 0,
          );

      // ✅ expected backend shape:
      // { success: true, data: { messages: [ ... ] } }
      final data = res.data;
      final List<dynamic> list =
          (data is Map &&
              data["data"] is Map &&
              (data["data"]["messages"] is List))
          ? List<dynamic>.from(data["data"]["messages"] as List)
          : const [];

      final msgs = list
          .whereType<Map>()
          .map((m) => ChatMessage.fromHttpJson(Map<String, dynamic>.from(m)))
          .toList();

      // sort oldest -> newest
      msgs.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      state = state.copyWith(messages: msgs, loading: false, error: null);
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? (e.response?.data["message"]?.toString())
          : null;

      state = state.copyWith(
        loading: false,
        error: msg ?? "Failed to load messages",
      );
    } catch (_) {
      state = state.copyWith(loading: false, error: "Failed to load messages");
    }
  }

  // optimistic send
  void sendText({
    required String chatId,
    required String senderId,
    required String clientMessageId,
    required String content,
  }) {
    final optimistic = ChatMessage(
      chatId: chatId,
      senderId: senderId,
      clientMessageId: clientMessageId,
      serverMessageId: null,
      content: content,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );

    state = state.copyWith(messages: [...state.messages, optimistic]);

    ref
        .read(socketServiceProvider)
        .sendMessage(
          localId: clientMessageId,
          chatId: chatId,
          content: content,
        );

    // mark as failed if no ack within 10s
    _ackTimers[clientMessageId]?.cancel();
    _ackTimers[clientMessageId] = Timer(const Duration(seconds: 10), () {
      final idx = state.messages.indexWhere(
        (m) => m.clientMessageId == clientMessageId,
      );
      if (idx == -1) return;

      final updated = [...state.messages];
      updated[idx] = updated[idx].copyWith(status: MessageStatus.failed);
      state = state.copyWith(messages: updated);
    });
  }

  void retryFailed({required String chatId, required String clientMessageId}) {
    final idx = state.messages.indexWhere(
      (m) => m.clientMessageId == clientMessageId,
    );
    if (idx == -1) return;

    final msg = state.messages[idx];
    final updated = [...state.messages];
    updated[idx] = msg.copyWith(status: MessageStatus.sending);
    state = state.copyWith(messages: updated);

    ref
        .read(socketServiceProvider)
        .sendMessage(
          localId: clientMessageId,
          chatId: chatId,
          content: msg.content,
        );

    _ackTimers[clientMessageId]?.cancel();
    _ackTimers[clientMessageId] = Timer(const Duration(seconds: 10), () {
      final j = state.messages.indexWhere(
        (m) => m.clientMessageId == clientMessageId,
      );
      if (j == -1) return;

      final u = [...state.messages];
      u[j] = u[j].copyWith(status: MessageStatus.failed);
      state = state.copyWith(messages: u);
    });
  }

  void typingStart({required String chatId}) {}

  void typingStop({required String chatId}) {}
}

final chatRoomNotifierProvider =
    NotifierProviderFamily<ChatRoomNotifier, ChatRoomState, String>(
      ChatRoomNotifier.new,
    );

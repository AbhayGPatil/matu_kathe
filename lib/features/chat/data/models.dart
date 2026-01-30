// lib/features/chat/data/models.dart

enum MessageStatus { sending, sent, delivered, read, failed }

class ChatMessage {
  final String chatId;
  final String senderId;
  final String clientMessageId;
  final String? serverMessageId;
  final String content;
  final DateTime createdAt;
  final MessageStatus status;

  const ChatMessage({
    required this.chatId,
    required this.senderId,
    required this.clientMessageId,
    required this.serverMessageId,
    required this.content,
    required this.createdAt,
    required this.status,
  });

  ChatMessage copyWith({
    String? chatId,
    String? senderId,
    String? clientMessageId,
    String? serverMessageId,
    String? content,
    DateTime? createdAt,
    MessageStatus? status,
  }) {
    return ChatMessage(
      chatId: chatId ?? this.chatId,
      senderId: senderId ?? this.senderId,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      serverMessageId: serverMessageId ?? this.serverMessageId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
    );
  }

  factory ChatMessage.fromReceiveJson(Map<String, dynamic> json) {
    final chatId = (json["chatId"] ?? json["chat_id"] ?? json["chat"] ?? "")
        .toString();
    final senderId =
        (json["senderId"] ?? json["sender_id"] ?? json["sender"] ?? "")
            .toString();

    final serverId =
        (json["serverMessageId"] ?? json["id"] ?? json["messageId"])
            ?.toString();

    final clientId =
        (json["clientMessageId"] ??
                json["clientMessageId"] ??
                json["localId"] ??
                json["messageUuid"] ??
                serverId ??
                "client-${DateTime.now().microsecondsSinceEpoch}")
            .toString();

    final content = (json["content"] ?? json["message"] ?? "").toString();

    final createdAtRaw =
        (json["createdAt"] ?? json["created_at"] ?? json["timestamp"])
            ?.toString();

    DateTime createdAt;
    try {
      createdAt = createdAtRaw != null && createdAtRaw.isNotEmpty
          ? DateTime.parse(createdAtRaw)
          : DateTime.now();
    } catch (_) {
      createdAt = DateTime.now();
    }

    return ChatMessage(
      chatId: chatId,
      senderId: senderId,
      clientMessageId: clientId,
      serverMessageId: serverId,
      content: content,
      createdAt: createdAt,
      status: MessageStatus.sent,
    );
  }

  factory ChatMessage.fromHttpJson(Map<String, dynamic> json) {
    final chatId = (json["chatId"] ?? json["chat_id"] ?? json["chat"] ?? "")
        .toString();
    final senderId =
        (json["senderId"] ?? json["sender_id"] ?? json["sender"] ?? "")
            .toString();

    final serverId =
        (json["id"] ?? json["serverMessageId"] ?? json["messageId"])
            ?.toString();

    final clientId =
        (json["clientMessageId"] ??
                json["clientMessageId"] ??
                json["localId"] ??
                json["message_uuid"] ??
                json["messageUuid"] ??
                serverId ??
                "client-${DateTime.now().microsecondsSinceEpoch}")
            .toString();

    final content = (json["message"] ?? json["content"] ?? "").toString();

    final createdAtRaw =
        (json["createdAt"] ?? json["created_at"] ?? json["timestamp"])
            ?.toString();

    DateTime createdAt;
    try {
      createdAt = createdAtRaw != null && createdAtRaw.isNotEmpty
          ? DateTime.parse(createdAtRaw)
          : DateTime.now();
    } catch (_) {
      createdAt = DateTime.now();
    }

    return ChatMessage(
      chatId: chatId,
      senderId: senderId,
      clientMessageId: clientId,
      serverMessageId: serverId,
      content: content,
      createdAt: createdAt,
      status: MessageStatus.sent,
    );
  }
}

// ---------------------------
// CHAT LIST MODELS (MATCH BACKEND)
// ---------------------------

class ChatParticipant {
  final String id;
  final String username;
  final String email;

  ChatParticipant({
    required this.id,
    required this.username,
    required this.email,
  });

  factory ChatParticipant.fromJson(Map<String, dynamic> json) {
    return ChatParticipant(
      id: (json["id"] ?? "").toString(),
      username: (json["username"] ?? "").toString(),
      email: (json["email"] ?? "").toString(),
    );
  }
}

class ChatLastMessage {
  final String id;
  final String message;
  final String senderId;
  final DateTime createdAt;

  ChatLastMessage({
    required this.id,
    required this.message,
    required this.senderId,
    required this.createdAt,
  });

  factory ChatLastMessage.fromJson(Map<String, dynamic> json) {
    final createdRaw = (json["created_at"] ?? json["createdAt"] ?? "")
        .toString();

    DateTime dt;
    try {
      dt = createdRaw.isNotEmpty ? DateTime.parse(createdRaw) : DateTime.now();
    } catch (_) {
      dt = DateTime.now();
    }

    return ChatLastMessage(
      id: (json["id"] ?? "").toString(),
      message: (json["message"] ?? "").toString(),
      senderId: (json["sender_id"] ?? json["senderId"] ?? "").toString(),
      createdAt: dt,
    );
  }
}

class ChatListItem {
  final String chatId;
  final bool isGroup;
  final String title; // other username OR group name
  final String subtitle; // last message
  final int unreadCount; // backend doesn’t send it -> 0 for now
  final DateTime updatedAt;
  final String otherUserId; // useful for future

  ChatListItem({
    required this.chatId,
    required this.isGroup,
    required this.title,
    required this.subtitle,
    required this.unreadCount,
    required this.updatedAt,
    required this.otherUserId,
  });

  /// Backend chat object:
  /// {id,name,is_group,updated_at,participants:[...],last_message:{...}}
  factory ChatListItem.fromApiJson(
    Map<String, dynamic> json, {
    required String myUserId,
  }) {
    final chatId = (json["id"] ?? json["chatId"] ?? "").toString();
    final isGroup = json["is_group"] == true || json["isGroup"] == true;

    // updated_at
    final updatedRaw = (json["updated_at"] ?? json["updatedAt"] ?? "")
        .toString();
    DateTime updatedAt;
    try {
      updatedAt = DateTime.parse(updatedRaw);
    } catch (_) {
      updatedAt = DateTime.now();
    }

    // participants
    final participants = <ChatParticipant>[];
    final participantsRaw = json["participants"];
    if (participantsRaw is List) {
      for (final p in participantsRaw) {
        if (p is Map) {
          participants.add(
            ChatParticipant.fromJson(Map<String, dynamic>.from(p)),
          );
        }
      }
    }

    // pick "other" user in 1-1 chat
    ChatParticipant? other;
    final me = myUserId.toString();
    for (final p in participants) {
      if (p.id.toString() != me) {
        other = p;
        break;
      }
    }
    other ??= participants.isNotEmpty ? participants.first : null;

    // title
    final name = (json["name"] ?? "").toString();
    final title = isGroup
        ? (name.isNotEmpty ? name : "Group")
        : (other?.username.isNotEmpty == true
              ? other!.username
              : (other?.email.isNotEmpty == true ? other!.email : "Chat"));

    // last message
    String subtitle = "No messages yet";
    final lastRaw = json["last_message"];
    if (lastRaw is Map) {
      final last = ChatLastMessage.fromJson(Map<String, dynamic>.from(lastRaw));
      if (last.message.isNotEmpty) subtitle = last.message;
    }

    return ChatListItem(
      chatId: chatId,
      isGroup: isGroup,
      title: title,
      subtitle: subtitle,
      unreadCount: 0,
      updatedAt: updatedAt,
      otherUserId: other?.id.toString() ?? "",
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../providers.dart';
import '../../auth/controllers/auth_notifier.dart';
import '../controllers/chat_room_notifier.dart';
import '../data/models.dart';

class ChatRoomPage extends ConsumerStatefulWidget {
  final String chatId;
  final String title;

  const ChatRoomPage({super.key, required this.chatId, required this.title});

  @override
  ConsumerState<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends ConsumerState<ChatRoomPage> {
  final _textCtrl = TextEditingController();
  final _uuid = const Uuid();

  Timer? _typingDebounce;
  bool _isTyping = false;

  @override
  void initState() {
    super.initState();

    // ✅ MUST: join socket room after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(socketServiceProvider).joinChat(chatId: widget.chatId);
    });
  }

  @override
  void dispose() {
    _typingDebounce?.cancel();

    // ✅ guarantee typing_stop when leaving screen
    if (_isTyping) {
      ref
          .read(chatRoomNotifierProvider(widget.chatId).notifier)
          .typingStop(chatId: widget.chatId);
    }

    _textCtrl.dispose();
    super.dispose();
  }

  void _onTypingChanged(String text) {
    final notifier = ref.read(chatRoomNotifierProvider(widget.chatId).notifier);

    // user started typing
    if (text.trim().isNotEmpty && !_isTyping) {
      _isTyping = true;
      notifier.typingStart(chatId: widget.chatId);
    }

    // debounce stop typing
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(milliseconds: 600), () {
      if (_isTyping) {
        _isTyping = false;
        notifier.typingStop(chatId: widget.chatId);
      }
    });

    // if cleared text, stop immediately (feels snappier)
    if (text.trim().isEmpty && _isTyping) {
      _isTyping = false;
      notifier.typingStop(chatId: widget.chatId);
    }
  }

  void _send(bool connected) {
    final txt = _textCtrl.text.trim();
    if (txt.isEmpty) return;

    final auth = ref.read(authNotifierProvider);
    if (auth is! AuthAuthed) return;

    // Optional safety: if offline, don't send (prevents orange failed flood)
    if (!connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You are offline. Message not sent.")),
      );
      return;
    }

    final clientMessageId = _uuid.v4();

    ref
        .read(chatRoomNotifierProvider(widget.chatId).notifier)
        .sendText(
          chatId: widget.chatId,
          senderId: auth.userId,
          clientMessageId: clientMessageId,
          content: txt,
        );

    _textCtrl.clear();

    // stop typing after send
    if (_isTyping) {
      _isTyping = false;
      ref
          .read(chatRoomNotifierProvider(widget.chatId).notifier)
          .typingStop(chatId: widget.chatId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(chatRoomNotifierProvider(widget.chatId));
    final auth = ref.watch(authNotifierProvider);
    final myId = auth is AuthAuthed ? auth.userId : "";

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                room.connected ? "● Online" : "● Offline",
                style: TextStyle(
                  fontSize: 12,
                  color: room.connected ? Colors.green : Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: room.loading
                ? const Center(child: CircularProgressIndicator())
                : (room.messages.isEmpty
                      ? const Center(child: Text("No messages yet"))
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          itemCount: room.messages.length,
                          itemBuilder: (context, i) {
                            // reverse=true: render from end
                            final msg =
                                room.messages[room.messages.length - 1 - i];
                            final isMe = msg.senderId == myId;

                            return _Bubble(
                              isMe: isMe,
                              text: msg.content,
                              time: _fmtTime(msg.createdAt),
                              status: msg.status,
                              onRetry: msg.status == MessageStatus.failed
                                  ? () {
                                      ref
                                          .read(
                                            chatRoomNotifierProvider(
                                              widget.chatId,
                                            ).notifier,
                                          )
                                          .retryFailed(
                                            chatId: widget.chatId,
                                            clientMessageId:
                                                msg.clientMessageId,
                                          );
                                    }
                                  : null,
                            );
                          },
                        )),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      onChanged: _onTypingChanged,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(room.connected),
                      decoration: InputDecoration(
                        hintText: "Message...",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: () => _send(room.connected),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return "$h:$m";
  }
}

class _Bubble extends StatelessWidget {
  final bool isMe;
  final String text;
  final String time;
  final MessageStatus status;
  final VoidCallback? onRetry;

  const _Bubble({
    required this.isMe,
    required this.text,
    required this.time,
    required this.status,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isMe ? Colors.blue.shade600 : Colors.grey.shade200;
    final fg = isMe ? Colors.white : Colors.black87;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  style: TextStyle(color: fg, fontSize: 15, height: 1.2),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: TextStyle(color: fg.withOpacity(0.75), fontSize: 11),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 8),
                    _StatusIcon(
                      status: status,
                      color: fg.withOpacity(0.9),
                      onRetry: onRetry,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final MessageStatus status;
  final Color color;
  final VoidCallback? onRetry;

  const _StatusIcon({required this.status, required this.color, this.onRetry});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case MessageStatus.sending:
        return SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        );
      case MessageStatus.sent:
        return Icon(Icons.check, size: 16, color: color);
      case MessageStatus.delivered:
        return Icon(Icons.done_all, size: 16, color: color);
      case MessageStatus.read:
        return Icon(Icons.done_all, size: 16, color: Colors.green.shade300);
      case MessageStatus.failed:
        return InkWell(
          onTap: onRetry,
          child: Icon(
            Icons.error_outline,
            size: 16,
            color: Colors.red.shade300,
          ),
        );
    }
  }
}

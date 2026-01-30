import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;

class SocketService {
  io.Socket? _socket;

  final _receiveController = StreamController<Map<String, dynamic>>.broadcast();
  final _ackController = StreamController<Map<String, dynamic>>.broadcast();
  final _connController = StreamController<bool>.broadcast();

  Stream<Map<String, dynamic>> get onReceive => _receiveController.stream;
  Stream<Map<String, dynamic>> get onAck => _ackController.stream;
  Stream<bool> get onConnected => _connController.stream;

  bool get isConnected => _socket?.connected ?? false;

  void connect({required String socketUrl, required String jwt}) {
    disconnect();

    final opts = io.OptionBuilder()
        .setTransports(['websocket'])
        .enableReconnection()
        .setReconnectionAttempts(999999)
        .setReconnectionDelay(500)
        .setReconnectionDelayMax(4000)
        // ✅ preferred: auth token in handshake
        .setAuth({'token': jwt})
        // ✅ fallback: some servers accept auth header
        .setExtraHeaders({'Authorization': 'Bearer $jwt'})
        .disableAutoConnect()
        .build();

    _socket = io.io(socketUrl, opts);

    _socket!.onConnect((_) {
      print("🟣 SOCKET connected");
      _connController.add(true);
    });

    _socket!.onDisconnect((_) {
      print("🟣 SOCKET disconnected");
      _connController.add(false);
    });

    _socket!.onConnectError((e) {
      print("🔴 SOCKET connect_error: $e");
    });

    _socket!.onError((e) {
      print("🔴 SOCKET error: $e");
    });

    // ✅ receive_message
    _socket!.on("receive_message", (data) {
      final m = _asMap(data);
      if (m != null) _receiveController.add(m);
    });

    // ✅ message_ack (server might emit this)
    _socket!.on("message_ack", (data) {
      final m = _asMap(data);
      if (m != null) _ackController.add(m);
    });

    // ✅ server error event (optional)
    _socket!.on("error", (data) {
      print("🔴 SOCKET server error event: $data");
    });

    _socket!.connect();
  }

  void disconnect() {
    try {
      _socket?.disconnect();
      _socket?.dispose();
    } catch (_) {}
    _socket = null;
  }

  /// ✅ MUST when opening chat room
  void joinChat({required String chatId}) {
    _socket?.emit("join_chat", {"chatId": int.tryParse(chatId) ?? chatId});
  }

  /// ✅ FIX #3:
  /// keep your app signature (localId, chatId, content)
  /// but emit payload in a way backend accepts.
  ///
  /// We send BOTH keys to be safe:
  /// - message (server expects)
  /// - clientMessageId OR messageUuid for ack mapping
  void sendMessage({
    required String localId,
    required String chatId,
    required String content,
  }) {
    final payload = {
      "chatId": _toIntOrString(chatId),
      "message": content,

      // ✅ send both IDs (backend may use any one)
      "clientMessageId": localId,
      "messageUuid": localId,
      "localId": localId,
    };

    print("🟣 SOCKET emit send_message: $payload");
    _socket?.emit("send_message", payload);
  }

  void typingStart({required String chatId}) {
    final payload = {"chatId": _toIntOrString(chatId)};
    _socket?.emit("typing_start", payload);
  }

  void typingStop({required String chatId}) {
    final payload = {"chatId": _toIntOrString(chatId)};
    _socket?.emit("typing_stop", payload);
  }

  Map<String, dynamic>? _asMap(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  dynamic _toIntOrString(String v) {
    final i = int.tryParse(v);
    return i ?? v;
  }

  void dispose() {
    disconnect();
    _receiveController.close();
    _ackController.close();
    _connController.close();
  }
}

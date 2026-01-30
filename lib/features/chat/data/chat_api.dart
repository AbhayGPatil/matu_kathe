import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/http_client.dart';

class ChatApi {
  final Dio _dio;
  ChatApi(this._dio);

  Options _auth(String jwt) =>
      Options(headers: {"Authorization": "Bearer $jwt"});

  Future<Response> getChats({required String jwt}) {
    return _dio.get("/api/chats", options: _auth(jwt));
  }

  Future<Response> getChatUsers({required String jwt}) {
    return _dio.get("/api/chats/users", options: _auth(jwt));
  }

  Future<Response> createChat({
    required String jwt,
    required List<int> participantIds,
    String? name,
  }) {
    return _dio.post(
      "/api/chats",
      options: _auth(jwt),
      data: {"participantIds": participantIds, if (name != null) "name": name},
    );
  }

  Future<Response> getMessages({
    required String jwt,
    required String chatId,
    int limit = 50,
    int offset = 0,
  }) {
    return _dio.get(
      "/api/chats/$chatId/messages",
      queryParameters: {"limit": limit, "offset": offset},
      options: _auth(jwt),
    );
  }

  Future sendMessageHttp({required String jwt, required String chatId, required String message, required String clientMessageId}) async {}
}

/// ✅ TOP-LEVEL provider
final chatApiProvider = Provider<ChatApi>((ref) {
  final dio = ref.read(dioProvider);
  return ChatApi(dio);
});

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matu_kathe/features/chat/controllers/chat_list_notifier.dart';

import '../../../core/secure_store.dart';
import '../../../providers.dart';
import '../data/auth_api.dart';

sealed class AuthState {
  const AuthState();
}

class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class AuthUnauthed extends AuthState {
  const AuthUnauthed();
}

class AuthAuthed extends AuthState {
  final String accessToken;
  final String userId; // keep as String for UI
  final String email;

  const AuthAuthed({
    required this.accessToken,
    required this.userId,
    required this.email,
  });
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
}

class AuthNotifier extends Notifier<AuthState> {
  late final SecureStore _store = ref.read(secureStoreProvider);
  late final AuthApi _api = ref.read(authApiProvider);

  @override
  AuthState build() {
    // Fire-and-forget bootstrap
    _bootstrap();
    return const AuthUnknown();
  }

  // Accepts: {token: ...}, {accessToken: ...}, {data:{token:...}}
  String? _extractTokenDeep(dynamic data) {
    if (data is Map) {
      final v1 = data["accessToken"];
      if (v1 is String && v1.isNotEmpty) return v1;

      final v2 = data["token"];
      if (v2 is String && v2.isNotEmpty) return v2;

      final nested = data["data"];
      if (nested is Map) {
        final v3 = nested["accessToken"];
        if (v3 is String && v3.isNotEmpty) return v3;

        final v4 = nested["token"];
        if (v4 is String && v4.isNotEmpty) return v4;
      }
    }
    return null;
  }

  Future<(String userId, String email)> _fetchMe(String token) async {
    final res = await _api.me(jwt: token);
    print("🟦 /api/auth/me status: ${res.statusCode}");
    print("🟦 /api/auth/me data: ${res.data}");

    if (res.data is Map) {
      final m = Map<String, dynamic>.from(res.data as Map);

      // possible shapes:
      // { id: 1, email: "...", username: "..." }
      // { user: { id: 1, email: "..." } }
      final user = (m["user"] is Map)
          ? Map<String, dynamic>.from(m["user"])
          : m;

      final id = (user["id"] ?? user["userId"] ?? "").toString();
      final email = (user["email"] ?? "").toString();

      return (id.isEmpty ? "me" : id, email);
    }

    return ("me", "");
  }

  // Tries to pull email/userId if backend sends it.
  // Supports many shapes:
  // {user:{id/email}} OR {user:{userId/email}} OR {email/userId} OR nothing.
  (String userId, String email) _extractUserDeep(dynamic data) {
    String userId = "me";
    String email = "";

    if (data is Map) {
      // direct fields
      final e1 = data["email"];
      if (e1 is String) email = e1;

      final u1 = data["userId"];
      if (u1 != null) userId = u1.toString();

      final u2 = data["id"];
      if (u2 != null) userId = u2.toString();

      // nested user
      final user = data["user"];
      if (user is Map) {
        final e2 = user["email"];
        if (e2 is String) email = e2;

        final u3 = user["userId"];
        if (u3 != null) userId = u3.toString();

        final u4 = user["id"];
        if (u4 != null) userId = u4.toString();
      }

      // nested data.user
      final nested = data["data"];
      if (nested is Map) {
        final user2 = nested["user"];
        if (user2 is Map) {
          final e3 = user2["email"];
          if (e3 is String) email = e3;

          final u5 = user2["userId"];
          if (u5 != null) userId = u5.toString();

          final u6 = user2["id"];
          if (u6 != null) userId = u6.toString();
        }
      }
    }

    return (userId, email);
  }

  Future<void> _bootstrap() async {
    final token = await _store.readJwt();
    if (token == null || token.isEmpty) {
      state = const AuthUnauthed();
      return;
    }

    try {
      final (meId, meEmail) = await _fetchMe(token);
      state = AuthAuthed(accessToken: token, userId: meId, email: meEmail);
    } catch (_) {
      // token exists but /me failed -> treat as unauth
      await _store.clearJwt();
      state = const AuthUnauthed();
    }
  }

  Future<void> logout() async {
    await _store.clearJwt();

    // reset chat state so next login doesn't see old chats/messages
    ref.invalidate(chatListNotifierProvider);
    // if you used any family chatRoom providers, invalidate them too
    // (not required, but safe)
    // ref.invalidate(chatRoomNotifierProvider);

    state = const AuthUnauthed();
  }

  /// LOGIN: POST /api/auth/login {email,password}
  Future<void> login(String email, String password) async {
    state = const AuthLoading();

    // 🔥 MUST: clear old user token first
    await _store.clearJwt();

    try {
      final res = await _api.login(email: email, password: password);

      // 🔍 Debug logs
      print("🟢 LOGIN status: ${res.statusCode}");
      print("🟢 LOGIN data: ${res.data}");

      final token = _extractTokenDeep(res.data);

      if (token == null) {
        state = const AuthError("Token missing in response");
        return;
      }

      // 🔐 Persist new token
      await _store.writeJwt(token);

      // ✅ ALWAYS trust /me for identity
      final (meId, meEmail) = await _fetchMe(token);

      state = AuthAuthed(
        accessToken: token,
        userId: meId,
        email: meEmail.isNotEmpty ? meEmail : email,
      );
    } catch (e) {
      print("❌ LOGIN failed: $e");
      state = const AuthUnauthed();
    }
  }

  /// REQUEST OTP: POST /api/auth/register/request-otp {email,password,username}
  Future<int?> requestOtp(
    String email,
    String password,
    String username,
  ) async {
    try {
      final res = await _api.requestOtp(
        email: email,
        password: password,
        username: username,
      );
      return res.statusCode;
    } on DioException catch (e) {
      print("❌ OTP DioException type: ${e.type}");
      print("❌ OTP message: ${e.message}");
      print(
        "❌ OTP request: ${e.requestOptions.method} ${e.requestOptions.baseUrl}${e.requestOptions.path}",
      );
      print("❌ OTP data: ${e.requestOptions.data}");
      if (e.response != null) {
        print("❌ OTP response status: ${e.response?.statusCode}");
        print("❌ OTP response data: ${e.response?.data}");
      }
      return e.response?.statusCode;
    } catch (e) {
      print("❌ OTP unknown error: $e");
      return null;
    }
  }

  /// VERIFY OTP: POST /api/auth/register/verify-otp {email,otp}
  /// IMPORTANT: backend may or may not return token here.
  /// If token is missing, we still return status code and keep state unauth,
  /// then user can login.
  Future<int?> verifyOtp(String email, String otp) async {
    state = const AuthLoading();

    try {
      final res = await _api.verifyOtp(email: email, otp: otp);

      print("🟣 VERIFY OTP status: ${res.statusCode}");
      print("🟣 VERIFY OTP data: ${res.data}");

      final token = _extractTokenDeep(res.data);

      // Some backends only "verify" and do NOT return token.
      // In that case, show success message in UI and ask user to login.
      if (token == null) {
        state = const AuthUnauthed();
        return res.statusCode;
      }

      final (userId, userEmail) = _extractUserDeep(res.data);

      await _store.writeJwt(token);

      state = AuthAuthed(
        accessToken: token,
        userId: userId,
        email: userEmail.isNotEmpty ? userEmail : email,
      );

      return res.statusCode;
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? (e.response?.data["message"]?.toString())
          : null;

      print("❌ VERIFY OTP DioException: ${e.type} ${e.message}");
      print("❌ VERIFY OTP response status: ${e.response?.statusCode}");
      print("❌ VERIFY OTP response data: ${e.response?.data}");

      state = AuthError(msg ?? "OTP verification failed.");
      return e.response?.statusCode;
    } catch (e) {
      print("❌ VERIFY OTP unknown error: $e");
      state = const AuthError("OTP verification failed.");
      return null;
    }
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

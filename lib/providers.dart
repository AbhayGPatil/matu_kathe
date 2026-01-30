import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'core/http_client.dart';
import 'core/secure_store.dart';
import 'features/auth/data/auth_api.dart';
import 'features/chat/data/chat_api.dart';
import 'features/chat/data/socket_service.dart';

final secureStorageProvider = Provider((ref) => const FlutterSecureStorage());
final secureStoreProvider = Provider(
  (ref) => SecureStore(ref.watch(secureStorageProvider)),
);

final dioProvider = Provider((ref) => buildDio());

final authApiProvider = Provider((ref) => AuthApi(ref.watch(dioProvider)));
final chatApiProvider = Provider((ref) => ChatApi(ref.watch(dioProvider)));

final socketServiceProvider = Provider((ref) {
  final s = SocketService();
  ref.onDispose(s.dispose);
  return s;
});

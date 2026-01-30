import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStore {
  static const _kJwt = "jwt";

  final FlutterSecureStorage _storage;
  SecureStore(this._storage);

  Future<void> writeJwt(String jwt) => _storage.write(key: _kJwt, value: jwt);
  Future<String?> readJwt() => _storage.read(key: _kJwt);
  Future<void> clearJwt() => _storage.delete(key: _kJwt);
}

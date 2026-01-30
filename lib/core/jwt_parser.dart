class JwtParser {
  static String? extractToken(dynamic data) {
    if (data is Map<String, dynamic>) {
      final v1 = data["accessToken"];
      if (v1 is String && v1.isNotEmpty) return v1;

      final v2 = data["token"];
      if (v2 is String && v2.isNotEmpty) return v2;
    }
    return null;
  }
}

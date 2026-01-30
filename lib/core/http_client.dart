import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';

Dio buildDio() {
  return Dio(
    BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
    ),
  );
}

/// ✅ Riverpod provider for Dio (single instance app-wide)
final dioProvider = Provider<Dio>((ref) {
  final dio = buildDio();

  // Optional: helpful debug logs
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        print("➡️ ${options.method} ${options.baseUrl}${options.path}");
        if (options.data != null) print("➡️ data: ${options.data}");
        if (options.queryParameters.isNotEmpty) {
          print("➡️ query: ${options.queryParameters}");
        }
        handler.next(options);
      },
      onResponse: (response, handler) {
        print("✅ ${response.statusCode} ${response.requestOptions.path}");
        handler.next(response);
      },
      onError: (e, handler) {
        print("❌ ${e.response?.statusCode} ${e.requestOptions.path}");
        if (e.response?.data != null) print("❌ data: ${e.response?.data}");
        handler.next(e);
      },
    ),
  );

  ref.onDispose(dio.close);
  return dio;
});

import 'package:dio/dio.dart';

class AuthApi {
  final Dio _dio;
  AuthApi(this._dio);

  Future<Response> requestOtp({
    required String email,
    required String password,
    required String username,
  }) {
    return _dio.post(
      "/api/auth/register/request-otp",
      data: {"email": email, "password": password, "username": username},
    );
  }

  Future<Response> verifyOtp({
    required String email,
    required String otp,
  }) {
    return _dio.post(
      "/api/auth/register/verify-otp",
      data: {"email": email, "otp": otp},
    );
  }

  Future<Response> login({
    required String email,
    required String password,
  }) {
    return _dio.post(
      "/api/auth/login",
      data: {"email": email, "password": password},
    );
  }

  Future<Response> me({required String jwt}) {
    return _dio.get(
      "/api/auth/me",
      options: Options(headers: {"Authorization": "Bearer $jwt"}),
    );
  }
}

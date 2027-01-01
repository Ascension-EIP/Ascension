// @date 2026-10-25
// @file auth_interceptor.dart
// @brief File description.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:dio/dio.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';

/// Interceptor that attaches the JWT Bearer token to outgoing requests
/// and handles token refresh on 401 Unauthorized responses.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.storage,
    required this.onSessionExpired,
    Dio Function(BaseOptions options)? dioFactory,
  }) : _dioFactory = dioFactory ?? Dio.new;

  static const String _retriedExtraKey = '_auth_retried';

  final SecureStorageService storage;
  final void Function() onSessionExpired;
  final Dio Function(BaseOptions options) _dioFactory;

  bool _isAuthEndpoint(String path) {
    return path.contains(ApiEndpoints.login) ||
        path.contains(ApiEndpoints.register) ||
        path.contains(ApiEndpoints.refreshToken);
  }

  Dio _createCleanDio(RequestOptions options) {
    return _dioFactory(
      BaseOptions(
        baseUrl: options.baseUrl,
        connectTimeout: options.connectTimeout,
        receiveTimeout: options.receiveTimeout,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );
  }

  Future<void> _expireSession() async {
    await storage.clearAuthData();
    onSessionExpired();
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthEndpoint(options.path)) {
      final token = await storage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final options = err.requestOptions;

    if (statusCode != 401 ||
        _isAuthEndpoint(options.path) ||
        options.extra[_retriedExtraKey] == true) {
      return handler.next(err);
    }

    final failedAuthHeader = options.headers['Authorization'] as String?;
    final currentAccessToken = await storage.getAccessToken();

    // Another queued request already refreshed the access token: retry directly
    // with the new token instead of calling /v1/auth/refresh again.
    if (currentAccessToken != null &&
        currentAccessToken.isNotEmpty &&
        failedAuthHeader != 'Bearer $currentAccessToken') {
      return _retryWithToken(options, currentAccessToken, handler);
    }

    final refreshToken = await storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      // If auth data was not already cleared by a preceding queued 401, expire session.
      if (currentAccessToken != null && currentAccessToken.isNotEmpty) {
        await _expireSession();
      }
      return handler.next(err);
    }

    final String? newAccessToken;
    try {
      final refreshDio = _createCleanDio(options);
      final refreshResponse = await refreshDio.put<Map<String, dynamic>>(
        ApiEndpoints.refreshToken,
        data: {'refresh_token': refreshToken},
      );

      final refreshStatus = refreshResponse.statusCode ?? 0;
      final responseData = refreshResponse.data;
      final isSuccess = refreshStatus >= 200 && refreshStatus < 300;
      final parsedAccessToken = responseData?['access_token'] as String?;

      if (!isSuccess ||
          parsedAccessToken == null ||
          parsedAccessToken.isEmpty) {
        return handler.next(err);
      }

      final newRefreshToken =
          responseData?['refresh_token'] as String? ?? refreshToken;

      await storage.saveTokens(
        accessToken: parsedAccessToken,
        refreshToken: newRefreshToken,
      );
      newAccessToken = parsedAccessToken;
    } on DioException catch (refreshErr) {
      final refreshStatus = refreshErr.response?.statusCode;
      if (refreshStatus == 401 || refreshStatus == 403) {
        await _expireSession();
      }
      return handler.next(err);
    } catch (_) {
      return handler.next(err);
    }

    return _retryWithToken(options, newAccessToken, handler);
  }

  Future<void> _retryWithToken(
    RequestOptions originalOptions,
    String accessToken,
    ErrorInterceptorHandler handler,
  ) async {
    originalOptions.headers['Authorization'] = 'Bearer $accessToken';
    originalOptions.extra[_retriedExtraKey] = true;

    try {
      final retryDio = _createCleanDio(originalOptions);
      final retryResponse = await retryDio.fetch<dynamic>(originalOptions);
      return handler.resolve(retryResponse);
    } on DioException catch (retryErr) {
      return handler.next(retryErr);
    } catch (retryErr) {
      return handler.next(
        DioException(requestOptions: originalOptions, error: retryErr),
      );
    }
  }
}

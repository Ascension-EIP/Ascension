// @date 2026-12-07
// @file auth_interceptor_test.dart
// @brief Unit tests for AuthInterceptor token refresh and session handling.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/interceptors/auth_interceptor.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';

class _InMemorySecureStorage extends SecureStorageService {
  _InMemorySecureStorage({this.accessToken, this.refreshToken})
    : super(const FlutterSecureStorage());

  String? accessToken;
  String? refreshToken;
  int clearCount = 0;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<void> clearAuthData() async {
    clearCount++;
    accessToken = null;
    refreshToken = null;
  }
}

typedef _RequestHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _RequestHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  Dio createDio({
    required _InMemorySecureStorage storage,
    required _RequestHandler handler,
    required void Function() onSessionExpired,
  }) {
    final adapter = _FakeHttpClientAdapter(handler);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        storage: storage,
        onSessionExpired: onSessionExpired,
        dioFactory: (options) {
          final cleanDio = Dio(options);
          cleanDio.httpClientAdapter = adapter;
          return cleanDio;
        },
      ),
    );
    return dio;
  }

  group('AuthInterceptor', () {
    test('refreshes access token on 401 when /v1/auth/refresh returns 201 Created and retries request', () async {
      final storage = _InMemorySecureStorage(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );
      var sessionExpiredCalls = 0;
      var refreshCalls = 0;

      final dio = createDio(
        storage: storage,
        onSessionExpired: () => sessionExpiredCalls++,
        handler: (options) async {
          if (options.path == ApiEndpoints.refreshToken) {
            refreshCalls++;
            expect(options.method, 'PUT');
            expect(options.data, {'refresh_token': 'valid-refresh'});
            return _jsonResponse(201, {
              'access_token': 'fresh-access',
              'token_type': 'Bearer',
              'expires_in': 900,
            });
          }

          if (options.headers['Authorization'] == 'Bearer fresh-access') {
            return _jsonResponse(200, {'ok': true});
          }

          return _jsonResponse(401, {'error': 'token expired'});
        },
      );

      final response = await dio.get<Map<String, dynamic>>('/v1/analysis/42');

      expect(response.statusCode, 200);
      expect(response.data, {'ok': true});
      expect(refreshCalls, 1);
      expect(storage.accessToken, 'fresh-access');
      expect(storage.refreshToken, 'valid-refresh');
      expect(storage.clearCount, 0);
      expect(sessionExpiredCalls, 0);
    });

    test('deduplicates concurrent 401 requests so /v1/auth/refresh is called only once', () async {
      final storage = _InMemorySecureStorage(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );
      var sessionExpiredCalls = 0;
      var refreshCalls = 0;

      final dio = createDio(
        storage: storage,
        onSessionExpired: () => sessionExpiredCalls++,
        handler: (options) async {
          if (options.path == ApiEndpoints.refreshToken) {
            refreshCalls++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return _jsonResponse(201, {
              'access_token': 'fresh-access',
              'token_type': 'Bearer',
              'expires_in': 900,
            });
          }

          if (options.headers['Authorization'] == 'Bearer fresh-access') {
            return _jsonResponse(200, {'path': options.path});
          }

          return _jsonResponse(401, {'error': 'token expired'});
        },
      );

      final responses = await Future.wait([
        dio.get<Map<String, dynamic>>('/v1/profile'),
        dio.get<Map<String, dynamic>>('/v1/sessions'),
        dio.get<Map<String, dynamic>>('/v1/analysis'),
      ]);

      expect(refreshCalls, 1);
      expect(sessionExpiredCalls, 0);
      expect(responses.map((r) => r.statusCode), [200, 200, 200]);
    });

    test(
      'clears auth data and notifies session expired when refresh returns 401',
      () async {
        final storage = _InMemorySecureStorage(
          accessToken: 'expired-access',
          refreshToken: 'revoked-refresh',
        );
        var sessionExpiredCalls = 0;

        final dio = createDio(
          storage: storage,
          onSessionExpired: () => sessionExpiredCalls++,
          handler: (options) async {
            if (options.path == ApiEndpoints.refreshToken) {
              return _jsonResponse(401, {'error': 'invalid refresh token'});
            }
            return _jsonResponse(401, {'error': 'token expired'});
          },
        );

        await expectLater(
          dio.get<dynamic>('/v1/profile'),
          throwsA(isA<DioException>()),
        );

        expect(storage.accessToken, isNull);
        expect(storage.refreshToken, isNull);
        expect(storage.clearCount, 1);
        expect(sessionExpiredCalls, 1);
      },
    );

    test('does NOT clear auth data or expire session when refresh fails with transient network or 5xx error', () async {
      final storage = _InMemorySecureStorage(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );
      var sessionExpiredCalls = 0;

      final dio = createDio(
        storage: storage,
        onSessionExpired: () => sessionExpiredCalls++,
        handler: (options) async {
          if (options.path == ApiEndpoints.refreshToken) {
            return _jsonResponse(503, {'error': 'service unavailable'});
          }
          return _jsonResponse(401, {'error': 'token expired'});
        },
      );

      await expectLater(
        dio.get<dynamic>('/v1/profile'),
        throwsA(isA<DioException>()),
      );

      expect(storage.accessToken, 'expired-access');
      expect(storage.refreshToken, 'valid-refresh');
      expect(storage.clearCount, 0);
      expect(sessionExpiredCalls, 0);
    });

    test('does NOT expire session when token refresh succeeds but retried request fails with 500', () async {
      final storage = _InMemorySecureStorage(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );
      var sessionExpiredCalls = 0;

      final dio = createDio(
        storage: storage,
        onSessionExpired: () => sessionExpiredCalls++,
        handler: (options) async {
          if (options.path == ApiEndpoints.refreshToken) {
            return _jsonResponse(201, {'access_token': 'fresh-access'});
          }
          if (options.headers['Authorization'] == 'Bearer fresh-access') {
            return _jsonResponse(500, {'error': 'internal server error'});
          }
          return _jsonResponse(401, {'error': 'token expired'});
        },
      );

      await expectLater(
        dio.get<dynamic>('/v1/analysis/42'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            500,
          ),
        ),
      );

      expect(storage.accessToken, 'fresh-access');
      expect(storage.refreshToken, 'valid-refresh');
      expect(storage.clearCount, 0);
      expect(sessionExpiredCalls, 0);
    });

    test('does NOT trigger refresh or session expiration on 401 from /v1/auth/login', () async {
      final storage = _InMemorySecureStorage(
        accessToken: 'existing-access',
        refreshToken: 'existing-refresh',
      );
      var sessionExpiredCalls = 0;
      var refreshCalls = 0;

      final dio = createDio(
        storage: storage,
        onSessionExpired: () => sessionExpiredCalls++,
        handler: (options) async {
          if (options.path == ApiEndpoints.refreshToken) {
            refreshCalls++;
          }
          expect(options.headers['Authorization'], isNull);
          return _jsonResponse(401, {'error': 'invalid credentials'});
        },
      );

      await expectLater(
        dio.post<dynamic>(ApiEndpoints.login, data: {'identifier': 'u'}),
        throwsA(isA<DioException>()),
      );

      expect(refreshCalls, 0);
      expect(storage.clearCount, 0);
      expect(sessionExpiredCalls, 0);
    });
  });
}
